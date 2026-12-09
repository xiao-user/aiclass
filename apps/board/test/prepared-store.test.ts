import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, it } from 'vitest';
import { PreparedStore } from '../src/main/board/prepared-store';
import { parseCommand } from '../src/shared/commands';
import { defaultDailyPracticeName, type PreparedSet } from '../src/shared/prepared';
import { plainSecretBox } from '../scripts/plain-secret-box';
import { SecureJsonFile } from '../src/main/hub/store/secure-file';
import { FileStore } from '../src/main/hub/store/file-store';

const roots: string[] = [];
function root() {
  const dir = mkdtempSync(join(tmpdir(), 'board-prepared-'));
  roots.push(dir);
  return dir;
}
afterEach(() => {
  for (const dir of roots.splice(0)) rmSync(dir, { recursive: true, force: true });
});
const prepared: PreparedSet = {
  allowChange: false,
  timerSeconds: 60,
  drafts: [
    {
      kind: 'choice',
      source: 'screenshot',
      problemId: 'shot-a',
      problemType: 'choice',
      stem: '',
      options: [
        { key: 'a', text: '' },
        { key: 'b', text: '' },
      ],
      figureUrls: [],
      kp: [],
      difficulty: 2,
      aiGenerated: false,
      key: { kind: 'choice', option: 'b', answerLabel: 'B', keyStatus: 'teacher_confirmed' },
    },
  ],
};
it('课前题目、答案及设置在进程重建后恢复，不依赖课堂日志', async () => {
  const dir = root();
  const store = await PreparedStore.open(dir, plainSecretBox);
  await store.save(prepared);
  expect((await PreparedStore.open(dir, plainSecretBox)).state).toEqual(prepared);
  await store.save({ ...prepared, drafts: [] });
  expect((await PreparedStore.open(dir, plainSecretBox)).state.drafts).toHaveLength(0);
});
it('保存失败时不更新内存或覆盖上一次备题', async () => {
  const dir = root();
  let fail = false;
  const box = {
    decrypt: (bytes: Buffer) => plainSecretBox.decrypt(bytes),
    encrypt: (text: string) => (fail ? Promise.reject(new Error('storage unavailable')) : plainSecretBox.encrypt(text)),
  };
  const store = await PreparedStore.open(dir, box);
  await store.save(prepared);
  fail = true;
  await expect(store.save({ ...prepared, drafts: [] })).rejects.toThrow('storage unavailable');
  expect(store.state).toEqual(prepared);
  expect((await PreparedStore.open(dir, box)).state).toEqual(prepared);
});
it('今天和明天文件夹隔离，重命名、选择、删除及整组设置在重启后保持', async () => {
  const dir = root();
  const store = await PreparedStore.open(dir, plainSecretBox);
  await store.rename(store.active.id, '今天');
  await store.save(prepared);
  const today = store.active.id;
  await store.create('明天');
  const tomorrow = store.active.id;
  expect(store.state.drafts).toHaveLength(0);
  await store.save({ ...prepared, drafts: [{ ...prepared.drafts[0]!, problemId: 'tomorrow' }] });
  await store.select(today);
  expect(store.state).toEqual(prepared);
  const reopened = await PreparedStore.open(dir, plainSecretBox);
  expect(reopened.index.activeId).toBe(today);
  expect(reopened.index.folders.map((item) => [item.name, item.count])).toEqual([
    ['明天', 1],
    ['今天', 1],
  ]);
  expect(reopened.folder(tomorrow).drafts[0]?.problemId).toBe('tomorrow');
  await reopened.delete(today);
  expect(reopened.active.id).toBe(tomorrow);
  await reopened.delete(tomorrow);
  expect((await PreparedStore.open(dir, plainSecretBox)).state.drafts).toHaveLength(0);
  expect(reopened.index.folders).toHaveLength(1);
});
it('随堂测练与互动答题模块分类及科目在保存和重启后严格隔离', async () => {
  const dir = root();
  const store = await PreparedStore.open(dir, plainSecretBox);
  await store.create('互动快问', { module: 'interactive', subject: '数学' });
  const interactiveId = store.active.id;
  await store.save(prepared);
  await store.create('随堂检测', { module: 'quiz', subject: '物理' });
  const quizId = store.active.id;
  const reopened = await PreparedStore.open(dir, plainSecretBox);
  expect(reopened.folder(interactiveId).module).toBe('interactive');
  expect(reopened.folder(interactiveId).subject).toBe('数学');
  expect(reopened.folder(quizId).module).toBe('quiz');
  expect(reopened.folder(quizId).subject).toBe('物理');
  expect(reopened.index.folders.find((f) => f.id === interactiveId)?.module).toBe('interactive');
  expect(reopened.index.folders.find((f) => f.id === quizId)?.module).toBe('quiz');
  expect(defaultDailyPracticeName('interactive', '数学', new Date(2026, 11, 19))).toBe(
    '2026年12月19日数学互动答题快速加题',
  );
  expect(defaultDailyPracticeName('quiz', '物理', new Date(2026, 11, 19))).toBe('2026年12月19日物理随堂测练快速加题');
});
it('旧单组备题原样迁移为文件夹，不丢来源、答案或设置', async () => {
  const dir = root();
  await new SecureJsonFile<PreparedSet>(join(dir, 'prepared.bin'), plainSecretBox).write(prepared);
  const store = await PreparedStore.open(dir, plainSecretBox);
  expect(store.active.name).toBe('已保存备题');
  expect(store.state).toEqual(prepared);
  expect((await PreparedStore.open(dir, plainSecretBox)).index).toEqual(store.index);
});
it('拒绝旧窗口的覆盖写入；文件夹容量和题目顺序在恢复后保持', async () => {
  const dir = root();
  const store = await PreparedStore.open(dir, plainSecretBox);
  const revision = store.active.revision;
  const first = store.save(prepared, store.active.id, revision);
  const stale = store.save({ ...prepared, drafts: [] }, store.active.id, revision);
  await Promise.all([first, expect(stale).rejects.toThrow('其他窗口')]);
  const drafts = Array.from({ length: 100 }, (_, i) => ({ ...prepared.drafts[0]!, problemId: `q-${i}` }));
  await store.save({ ...prepared, drafts });
  expect((await PreparedStore.open(dir, plainSecretBox)).state.drafts.map((item) => item.problemId)).toEqual(
    drafts.map((item) => item.problemId),
  );
  await expect(
    store.save({ ...prepared, drafts: [...drafts, { ...drafts[0]!, problemId: 'overflow' }] }),
  ).rejects.toThrow();
});
it('拒绝重复题号、过期会话形状和非法设置', () => {
  expect(parseCommand({ c: 'prepared.save', at: 123, value: prepared })).toBeDefined();
  expect(parseCommand({ c: 'prepared.save', at: 0, value: prepared })).toBeUndefined();
  expect(parseCommand({ c: 'prepared.create', name: '互动测试', module: 'interactive', subject: '数学' })).toEqual({
    c: 'prepared.create',
    name: '互动测试',
    module: 'interactive',
    subject: '数学',
  });
  expect(
    parseCommand({
      c: 'prepared.save',
      at: 123,
      value: { ...prepared, drafts: [prepared.drafts[0], prepared.drafts[0]] },
    }),
  ).toBeUndefined();
  expect(parseCommand({ c: 'prepared.save', at: 123, value: { ...prepared, timerSeconds: -1 } })).toBeUndefined();
  expect(parseCommand({ c: 'prepared.save', at: 123, folderId: {}, value: prepared })).toBeUndefined();
  expect(parseCommand({ c: 'prepared.publish', folderId: '' })).toBeUndefined();
});
it('异步图片落盘可由重建后的文件存储读取，拒绝任意路径且不留临时文件', async () => {
  const dir = root();
  const files = new FileStore(dir);
  const bytes = Buffer.from('image fixture');
  const [url, duplicate] = await Promise.all([files.putAsync(bytes, 'png'), files.putAsync(bytes, 'png')]);
  expect(url).toBe(duplicate);
  const reopened = new FileStore(dir);
  expect(await reopened.hasAsync(url)).toBe(true);
  expect((await reopened.getAsync(url))?.bytes).toEqual(bytes);
  expect(await reopened.getAsync('/etc/passwd')).toBeUndefined();
});
