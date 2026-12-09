import { createHash } from 'node:crypto';
import { readdir } from 'node:fs/promises';
import { join } from 'node:path';
import { GatewayClient, GatewayError, type GatewaySettings } from '../gateway/client';
import {
  ARCHIVE_IMAGE,
  ARCHIVE_LESSON_ID,
  readExerciseArchive,
  uploadExerciseArchive,
  type ExerciseArchive,
} from '../gateway/exercise-archive';
import { GatewaySettingsStore } from '../gateway/settings';
import { CloudClassroomClient } from '../hub/cloud-client';
import { FileStore } from '../hub/store/file-store';
import { ClassStore, EMPTY_ROSTER, type Roster } from '../hub/store/roster';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { PreparedStore } from './prepared-store';

export interface ClassroomAccess {
  readonly origin: string;
  readonly token: string;
}

export function classroomAccessFile(dataDir: string, box: SecretBox): SecureJsonFile<ClassroomAccess> {
  return new SecureJsonFile(join(dataDir, 'classroom-cloud.bin'), box);
}

interface MigrationOptions {
  readonly dataDir: string;
  readonly box: SecretBox;
  readonly classroom: ClassroomAccess;
  readonly gateway: GatewaySettings;
  readonly apply: boolean;
}

async function localArchives(dataDir: string, box: SecretBox) {
  const directory = join(dataDir, 'lessons');
  const names = await readdir(directory).catch((error: NodeJS.ErrnoException) => {
    if (error.code === 'ENOENT') return [];
    throw error;
  });
  const archives: ExerciseArchive[] = [];
  let seatOnly = 0;
  for (const lessonId of names.filter((name) => ARCHIVE_LESSON_ID.test(name)).sort()) {
    const path = join(directory, lessonId, 'events.jsonl');
    const snapshot = await new SecureJsonFile<Roster>(join(dataDir, 'exercise-archive', `${lessonId}.bin`), box).read(
      false,
    );
    const archive = await readExerciseArchive(path, snapshot ?? EMPTY_ROSTER);
    if (archive === undefined) continue;
    if (archive.lessonId !== lessonId) throw new Error('旧课次目录与内容不一致');
    if (archive.endedAt === null) throw new Error('有包含练习的本机课堂尚未结束，请先收课');
    if (snapshot === undefined) seatOnly += 1;
    archives.push(archive);
  }
  return { archives, seatOnly };
}

export async function migrateLocalClassroom(options: MigrationOptions) {
  const { dataDir, box } = options;
  const [folders, roster, history] = await Promise.all([
    PreparedStore.readMigrationSource(dataDir, box),
    ClassStore.readRoster(dataDir, box),
    localArchives(dataDir, box),
  ]);
  const files = new FileStore(dataDir);
  const urls = new Set([
    ...folders.flatMap((folder) => folder.drafts.flatMap((draft) => draft.figureUrls)),
    ...history.archives.flatMap((archive) => archive.figures),
  ]);
  for (const url of urls) {
    const expected = ARCHIVE_IMAGE.exec(url)?.[1]?.split('.')[0];
    const local = await files.getAsync(url);
    if (!local || createHash('sha256').update(local.bytes).digest('hex') !== expected)
      throw new Error('本机题图缺失或校验不符，导入尚未开始');
    if (local.bytes.length > 32 * 1024 * 1024) throw new Error('本机题图超过云端附件上限');
  }

  const cloud = new CloudClassroomClient(options.classroom.origin, options.classroom.token);
  const gateway = new GatewayClient(options.gateway, fetch, 30_000);
  await cloud.refresh();
  const remote = cloud.view();
  if (remote.classroomConnection !== 'connected') throw new Error('云课堂地址或凭据未通过验证');
  await gateway.archiveIndex(0);
  const existing = new Set<string>();
  for (const archive of history.archives) {
    try {
      await gateway.archivedLesson(archive.lessonId);
      existing.add(archive.lessonId);
    } catch (error) {
      if (!(error instanceof GatewayError) || error.status !== 404) throw error;
    }
  }
  const report = {
    mode: options.apply ? 'apply' : 'plan',
    folders: folders.length,
    questions: folders.reduce((n, folder) => n + folder.drafts.length, 0),
    figures: urls.size,
    students: roster.students.length,
    historicalLessons: history.archives.length,
    historicalLessonsWithSeatOnly: history.seatOnly,
    existingLessonsPreserved: existing.size,
    existingFolderIds: folders.filter((folder) => remote.preparation?.folders.some(({ id }) => id === folder.id))
      .length,
  };
  if (!options.apply) return report;

  cloud.verifyLocalImport();
  await gateway.verifyArchiveImport();
  if (roster.className || roster.students.length) await cloud.importRoster(roster);
  for (const folder of folders) await cloud.importPrepared(folder, files);
  const uploaded = new Set<string>();
  let addedLessons = 0;
  for (const archive of history.archives) {
    if (existing.has(archive.lessonId)) continue;
    try {
      await uploadExerciseArchive(gateway, archive, files, uploaded, true);
      addedLessons += 1;
    } catch (error) {
      if (!(error instanceof GatewayError) || error.status !== 412) throw error;
      existing.add(archive.lessonId);
    }
    const restored = await gateway.archivedLesson(archive.lessonId);
    if (
      !existing.has(archive.lessonId) &&
      (restored.items.length !== archive.items.length || restored.exercises.length !== archive.exerciseCount)
    )
      throw new Error('历史练习上传后对账失败');
  }
  await cloud.refresh();
  const verified = cloud.view();
  if (
    verified.classroomConnection !== 'connected' ||
    !folders.every((folder) =>
      verified.preparation?.folders.some(
        (remote) =>
          remote.id === folder.id && remote.count === folder.drafts.length && remote.revision === folder.revision,
      ),
    )
  )
    throw new Error('云端题组对账失败');

  await (await GatewaySettingsStore.open(dataDir, box, true)).write(options.gateway);
  await classroomAccessFile(dataDir, box).write(options.classroom);
  return { ...report, existingLessonsPreserved: existing.size, addedLessons, connectedOnNextLaunch: true };
}
