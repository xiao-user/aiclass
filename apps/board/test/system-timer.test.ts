import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, expect, it } from 'vitest';
import { SystemTimer } from '../src/main/board/system-timer';
import { plainSecretBox } from '../scripts/plain-secret-box';

const roots: string[] = [];
function root() {
  const value = mkdtempSync(join(tmpdir(), 'aiclass-timer-'));
  roots.push(value);
  return value;
}
afterEach(() => {
  for (const value of roots.splice(0)) rmSync(value, { recursive: true, force: true });
});

it('没有课堂也可开始，重建时沿用截止时间，到期不增加时长', async () => {
  let now = 100000;
  const dir = root();
  const timer = await SystemTimer.open(dir, plainSecretBox, () => now);
  await timer.set(120, null);
  now += 20000;
  const restored = await SystemTimer.open(dir, plainSecretBox, () => now);
  expect(restored.remaining()).toBe(100000);
  expect(restored.state.endsAt).toBe(timer.state.endsAt);
  now += 150000;
  expect(restored.remaining()).toBe(0);
  await restored.set(30, null);
  expect(restored.remaining()).toBe(30000);
});

it('停止后的重启不重新计时；损坏记录可重新设置', async () => {
  const dir = root();
  const timer = await SystemTimer.open(dir, plainSecretBox);
  await timer.set(60, null);
  await timer.set(null, null);
  expect((await SystemTimer.open(dir, plainSecretBox)).remaining()).toBeNull();
  writeFileSync(join(dir, 'timer.bin'), 'broken');
  const repaired = await SystemTimer.open(dir, plainSecretBox);
  expect(repaired.hasSaved).toBe(false);
  await repaired.set(30, null);
  expect(repaired.remaining()).toBeGreaterThan(29000);
});

it('暂停时间在进程重启后固定，重复命令不会延长计时', async () => {
  let now = 100000;
  const dir = root();
  const timer = await SystemTimer.open(dir, plainSecretBox, () => now);
  await timer.set(75, null);
  now += 12345;
  await Promise.all([timer.pause(), timer.pause()]);
  now += 180000;
  const restored = await SystemTimer.open(dir, plainSecretBox, () => now);
  expect(restored.state).toEqual({ endsAt: null, label: null, durationMs: 75000, pausedMs: 62655 });
  expect(restored.remaining()).toBeNull();
  await restored.resume();
  const deadline = now + 62655;
  now += 5000;
  await restored.resume();
  expect(restored.state).toEqual({ endsAt: deadline, label: null, durationMs: 75000 });
  now = deadline;
  await restored.pause();
  expect(restored.remaining()).toBe(0);
  expect(restored.state.pausedMs).toBeUndefined();
});
