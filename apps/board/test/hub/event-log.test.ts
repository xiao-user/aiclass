import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, it } from 'vitest';
import { EventLog } from '../../src/main/hub/store/event-log';

const roots: string[] = [];
afterEach(() => {
  for (const root of roots.splice(0)) rmSync(root, { recursive: true, force: true });
});
function root() {
  const path = mkdtempSync(join(tmpdir(), 'aiclass-event-log-'));
  roots.push(path);
  return path;
}

it('恢复顺序按开课时间，不能按随机 lessonId 排序', () => {
  const dir = root();
  for (const [id, at] of [
    ['les_zzzz', 100],
    ['les_aaaa', 200],
  ] as const) {
    const log = EventLog.create(dir, id);
    log.append([{ t: 'lesson.started', lessonId: id, joinToken: 'test', at }]);
    log.close();
  }
  expect(EventLog.unfinished(dir).map((path) => path.split('/').at(-2))).toEqual(['les_aaaa', 'les_zzzz']);
});

it('恢复完整但缺换行的尾事件，继续写入后仍能再次回放', () => {
  const log = EventLog.create(root(), 'les_test');
  const path = log.path;
  log.close();
  writeFileSync(path, JSON.stringify({ t: 'lesson.started', lessonId: 'les_test', joinToken: 'test', at: 1 }));
  const restored = EventLog.open(path);
  restored.log.append([{ t: 'timer.set', remainingMs: 30000, at: 2 }]);
  restored.log.close();
  const again = EventLog.open(path);
  try {
    expect(again.events.map((event) => event.t)).toEqual(['lesson.started', 'timer.set']);
  } finally {
    again.log.close();
  }
});
