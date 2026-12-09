import { mkdir, readFile, readdir, stat } from 'node:fs/promises';
import { join } from 'node:path';
import type { ArchiveSummary, ArchivedLesson } from '../../shared/exercise-archive';
import type { DomainEvent, EventOf } from '../hub/core/events';
import { Lesson } from '../hub/core/lesson';
import { buildExerciseStatistics } from '../hub/exercise-statistics';
import type { FileStore } from '../hub/store/file-store';
import type { Roster } from '../hub/store/roster';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { buildLessonItems } from '../hub/view-model';
import { SerialQueue } from '../serial-queue';
import { GatewayClient, GatewayError, type GatewaySettings } from './client';

export const ARCHIVE_LESSON_ID = /^les_[A-Za-z0-9_-]{1,76}$/;
export const ARCHIVE_IMAGE = /^\/files\/([0-9a-f]{64}\.(?:png|jpg|webp))$/;

export interface ExerciseArchive extends ArchiveSummary, ArchivedLesson {
  readonly events: readonly unknown[];
  readonly figures: readonly string[];
}

export async function readExerciseArchive(path: string, roster: Roster): Promise<ExerciseArchive | undefined> {
  const text = await readFile(path, 'utf8');
  const events = text
    .slice(0, text.lastIndexOf('\n') + 1)
    .trimEnd()
    .split('\n')
    .filter(Boolean)
    .map((line) => JSON.parse(line) as DomainEvent);
  if (!events.some((event) => event.t === 'item.opened')) return undefined;
  const lesson = Lesson.replay(events);
  const items = buildLessonItems(lesson, (seat) => roster.students.find((entry) => entry.seat === seat)?.name ?? '');
  const exercises = buildExerciseStatistics(lesson, roster.students);
  const exerciseEvents = events.filter(
    (
      event,
    ): event is EventOf<
      | 'item.opened'
      | 'item.closed'
      | 'item.revealed'
      | 'item.corrected'
      | 'item.voided'
      | 'answer.accepted'
      | 'lesson.ended'
    > => {
      switch (event.t) {
        case 'item.opened':
        case 'item.closed':
        case 'item.revealed':
        case 'item.corrected':
        case 'item.voided':
        case 'answer.accepted':
        case 'lesson.ended':
          return true;
        default:
          return false;
      }
    },
  );
  const figures = new Set(items.flatMap((item) => item.figureUrls));
  for (const event of exerciseEvents) {
    if (event.t === 'answer.accepted' && event.answer.kind === 'photo') figures.add(event.answer.url);
  }
  return {
    lessonId: lesson.lessonId,
    title: lesson.title ?? null,
    className: roster.className,
    startedAt: lesson.startedAt,
    endedAt: lesson.endedAt ?? null,
    revision: lesson.statisticsRevision,
    exerciseCount: exercises.length,
    exercises,
    items,
    events: exerciseEvents,
    figures: [...figures].filter((url) => ARCHIVE_IMAGE.test(url)),
  };
}

export async function uploadExerciseArchive(
  client: GatewayClient,
  archive: ExerciseArchive,
  files: FileStore,
  uploaded = new Set<string>(),
  insertOnly = false,
): Promise<void> {
  for (const url of archive.figures) {
    if (uploaded.has(url)) continue;
    const image = await files.getAsync(url);
    if (!image) throw new Error('练习图片丢失');
    await client.saveArchiveFigure(url.slice('/files/'.length), image.bytes);
    uploaded.add(url);
  }
  await client.saveArchive(archive, insertOnly);
}

export class ExerciseArchiveSync {
  private readonly queue = new SerialQueue();
  private readonly root: string;
  private readonly dataDir: string;
  private readonly box: SecretBox;
  private readonly files: FileStore;
  private readonly settings: () => GatewaySettings | undefined;
  private readonly completed = new Map<string, { size: number; rosterAt: number; revision: number }>();
  private readonly uploaded = new Set<string>();
  private readonly rosterByLesson = new Map<string, Roster>();
  private target: GatewaySettings | undefined;
  private readonly timer: NodeJS.Timeout;
  private lastSyncError: string | undefined;
  private syncing = false;
  private closed = false;

  constructor(dataDir: string, box: SecretBox, files: FileStore, settings: () => GatewaySettings | undefined) {
    this.root = join(dataDir, 'exercise-archive');
    this.dataDir = dataDir;
    this.box = box;
    this.files = files;
    this.settings = settings;
    this.timer = setInterval(() => this.sync(), 5_000);
    this.timer.unref();
    this.sync();
  }

  observe(lesson: Lesson | undefined, roster: Roster): void {
    if (this.closed || !lesson?.items.size || this.rosterByLesson.get(lesson.lessonId) === roster) return;
    const { lessonId } = lesson;
    this.rosterByLesson.set(lessonId, roster);
    void this.queue
      .run(() =>
        this.rosterFile(lessonId).write({
          className: roster.className,
          students: roster.students.map(({ seat, name }) => ({ seat, name })),
        }),
      )
      .catch((error: unknown) => {
        if (this.rosterByLesson.get(lessonId) === roster) this.rosterByLesson.delete(lessonId);
        console.warn('[practice archive roster]', error);
      });
  }

  sync(): void {
    const settings = this.settings();
    if (this.syncing || this.closed || !settings) return;
    this.syncing = true;
    if (this.target?.url !== settings.url || this.target.token !== settings.token) {
      this.target = settings;
      this.completed.clear();
      this.uploaded.clear();
    }
    void this.syncAll(settings)
      .then(() => {
        this.lastSyncError = undefined;
      })
      .catch((error: unknown) => {
        const message = error instanceof Error ? error.message : '同步失败';
        if (this.lastSyncError !== message) console.warn('[practice archive sync]', message);
        this.lastSyncError = message;
      })
      .finally(() => {
        this.syncing = false;
      });
  }

  private async syncAll(settings: GatewaySettings): Promise<void> {
    await this.queue.drain();
    await mkdir(this.root, { recursive: true });
    const client = new GatewayClient(settings);
    const names = await readdir(this.root);
    for (const name of names) {
      if (this.closed || settings !== this.settings()) return;
      const lessonId = name.slice(0, -4);
      if (!name.endsWith('.bin') || !ARCHIVE_LESSON_ID.test(lessonId)) continue;
      try {
        await this.syncLesson(client, lessonId, name);
      } catch (error) {
        if (error instanceof GatewayError && error.status !== 413 && error.status !== 422) throw error;
        console.warn('[practice archive lesson]', lessonId, error instanceof Error ? error.message : '同步失败');
      }
    }
  }

  private async syncLesson(client: GatewayClient, lessonId: string, name: string): Promise<void> {
    const log = join(this.dataDir, 'lessons', lessonId, 'events.jsonl');
    const [events, metadata] = await Promise.all([stat(log), stat(join(this.root, name))]);
    const previous = this.completed.get(lessonId);
    if (previous?.size === events.size && previous.rosterAt === metadata.mtimeMs) return;
    const roster = await this.rosterFile(lessonId).read();
    const archive = roster && (await readExerciseArchive(log, roster));
    if (!archive) return;
    if (previous?.revision !== archive.revision || previous.rosterAt !== metadata.mtimeMs)
      await uploadExerciseArchive(client, archive, this.files, this.uploaded);
    this.completed.set(lessonId, { size: events.size, rosterAt: metadata.mtimeMs, revision: archive.revision });
  }

  private rosterFile(lessonId: string): SecureJsonFile<Roster> {
    return new SecureJsonFile(join(this.root, `${lessonId}.bin`), this.box);
  }

  async close(): Promise<void> {
    this.closed = true;
    clearInterval(this.timer);
    await this.queue.drain();
  }
}
