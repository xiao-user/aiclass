import { mkdir, readFile, readdir, stat } from 'node:fs/promises';
import { join } from 'node:path';
import type { Answer, AnswerKey } from '@aiclass/classroom-protocol';
import type { ItemView } from '../../shared/board-view';
import type { ArchiveSummary, ArchivedLesson } from '../../shared/exercise-archive';
import type { DomainEvent, EventOf, StudentRef } from '../hub/core/events';
import { answerText } from '../hub/core/judge';
import { Lesson, type ItemState } from '../hub/core/lesson';
import { buildExerciseStatistics } from '../hub/exercise-statistics';
import type { FileStore } from '../hub/store/file-store';
import type { Roster } from '../hub/store/roster';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { SerialQueue } from '../serial-queue';
import { GatewayClient, GatewayError, type GatewaySettings } from './client';

function keyLabel(key: AnswerKey): string {
  if (key.answerLabel !== '') return key.answerLabel;
  switch (key.kind) {
    case 'choice':
      return key.option.toUpperCase();
    case 'multi_choice':
      return key.options.map((option) => option.toUpperCase()).join('、');
    case 'true_false':
      return key.value ? '对' : '错';
    case 'number':
    case 'expression':
      return key.text;
    case 'none':
      return '不判分';
  }
}

function answerLabel(answer: Answer): string {
  switch (answer.kind) {
    case 'choice':
      return answer.option.toUpperCase();
    case 'multi_choice':
      return [...answer.options]
        .sort()
        .map((option) => option.toUpperCase())
        .join('+');
    case 'true_false':
      return answer.value ? '对' : '错';
    case 'number':
    case 'expression':
      return answer.text.trim();
    case 'ink':
      return '手写';
    case 'photo':
      return '照片';
  }
}

function distributionOf(item: ItemState): ItemView['distribution'] {
  if (item.status === 'open' || item.item.kind === 'subjective') return null;
  const counts = new Map<string, { label: string; count: number; correct: boolean | null }>();
  if (item.item.kind === 'choice') {
    for (const option of item.item.problem.options)
      counts.set(option.key, { label: option.key.toUpperCase(), count: 0, correct: null });
  }
  if (item.item.kind === 'true_false') {
    counts.set('true', { label: '对', count: 0, correct: null });
    counts.set('false', { label: '错', count: 0, correct: null });
  }
  for (const [ref, submission] of item.submissions) {
    const key = answerText(submission.answer) ?? answerLabel(submission.answer);
    const entry = counts.get(key) ?? { label: answerLabel(submission.answer), count: 0, correct: null };
    entry.count += 1;
    if (item.status === 'revealed' && item.evidence === 'objective') {
      const verdict = item.verdicts?.get(ref);
      if (verdict !== undefined && verdict !== null) entry.correct = verdict;
    }
    counts.set(key, entry);
  }
  const rows = [...counts.values()];
  if (item.item.kind === 'choice' || item.item.kind === 'true_false') return rows;
  rows.sort((a, b) => b.count - a.count);
  if (rows.length <= 6) return rows;
  const rest = rows.slice(5).reduce((sum, row) => sum + row.count, 0);
  return [...rows.slice(0, 5), { label: '其他写法', count: rest, correct: null }];
}

function buildLessonItems(lesson: Lesson, nameOf: (seat: string) => string): ItemView[] {
  const label = (ref: StudentRef) => {
    const student = lesson.students.get(ref);
    return student === undefined ? ref : `${student.seat} ${nameOf(student.seat)}`;
  };
  return [...lesson.items.values()].map((item) => {
    const verdicts = item.verdicts;
    const joined = [...lesson.students.values()]
      .filter((student) => item.submissions.has(student.ref) || student.joinedAt <= (item.closedAt ?? Infinity))
      .map((student) => student.ref);
    let right = 0;
    let wrong = 0;
    for (const ref of joined) {
      const verdict = item.evidence === 'objective' ? verdicts?.get(ref) : null;
      if (verdict === true) right += 1;
      else if (verdict === false) wrong += 1;
    }
    return {
      itemId: item.itemId,
      kind: item.item.kind,
      ...(item.item.printedNumber === undefined ? {} : { printedNumber: item.item.printedNumber }),
      source: item.item.source,
      stem: item.item.problem.stem,
      options: item.item.problem.options,
      figureUrls: item.item.problem.figures.map((figure) => figure.url),
      kp: item.item.kp,
      status: item.status,
      ...(item.exerciseTitle === undefined ? {} : { exerciseTitle: item.exerciseTitle }),
      setId: item.setId ?? null,
      position: item.position ?? null,
      openedAt: item.openedAt,
      timerEndsAt: item.timerEndsAt ?? null,
      submitted: item.submissions.size,
      late: [...item.submissions.values()].filter((submission) => submission.lateAfterClose).length,
      excludedLate:
        item.status === 'revealed'
          ? item.excludedLate.size
          : [...item.submissions.values()].filter((submission) => submission.lateAfterClose).length,
      distribution: distributionOf(item),
      result: item.status === 'revealed' ? { right, wrong, ungraded: item.submissions.size - right - wrong } : null,
      evidence: item.evidence ?? null,
      key: { label: keyLabel(item.key), status: item.key.keyStatus },
      corrections: item.corrections,
      aiGenerated: item.item.aiGenerated,
      privateLists: {
        missing: joined.filter((ref) => !item.submissions.has(ref)).map(label),
        wrong: joined.filter((ref) => item.evidence === 'objective' && verdicts?.get(ref) === false).map(label),
        late: [...item.submissions.entries()]
          .filter(([, submission]) => submission.lateAfterClose)
          .map(([ref]) => ({ ref, label: label(ref) })),
      },
    };
  });
}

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
