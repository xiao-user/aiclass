import { afterEach, describe, expect, it, vi } from 'vitest';
import { ScreenProjection, type ScreenFrame } from '../src/main/board/screen-projection';
const frame: ScreenFrame = { bytes: new Uint8Array([1]), width: 1600, height: 900 };
const pending = () => {
  let resolve!: (frame: ScreenFrame) => void;
  const promise = new Promise<ScreenFrame>((done) => {
    resolve = done;
  });
  return { promise, resolve };
};
afterEach(() => vi.useRealTimers());
function setup(
  capture = vi.fn((_id: number) => Promise.resolve(frame)),
  publish = vi.fn(
    (_frame: ScreenFrame, _lessonId: string, _signal: AbortSignal): { ok: true } | Promise<{ ok: true }> => ({
      ok: true,
    }),
  ),
) {
  let lesson: string | undefined = 'lesson-1';
  const failed = vi.fn();
  const projection = new ScreenProjection({ lesson: () => lesson, capture, publish, failed });
  return {
    projection,
    publish,
    failed,
    capture,
    setLesson: (value: string | undefined) => {
      lesson = value;
    },
  };
}
describe('整屏投送生命周期', () => {
  it('固定源屏、串行更新，停止后不再采集', async () => {
    vi.useFakeTimers();
    const h = setup();
    expect(await h.projection.start(42)).toEqual({ ok: true });
    await vi.advanceTimersByTimeAsync(2500);
    expect(h.capture.mock.calls.map(([id]) => id)).toEqual([42, 42, 42]);
    h.projection.stop();
    await vi.advanceTimersByTimeAsync(5000);
    expect(h.capture).toHaveBeenCalledTimes(3);
  });
  it('首帧期间重复启动不提前成功，采集慢时不并发', async () => {
    vi.useFakeTimers();
    const work = pending();
    const h = setup(vi.fn((_id: number) => work.promise));
    const first = h.projection.start(42);
    const second = h.projection.start(42);
    await vi.advanceTimersByTimeAsync(5000);
    expect(h.capture).toHaveBeenCalledTimes(1);
    expect(h.publish).not.toHaveBeenCalled();
    work.resolve(frame);
    expect(await first).toEqual({ ok: true });
    expect(await second).toEqual({ ok: true });
    h.projection.stop();
  });
  it.each(['stop', 'lesson'] as const)('%s 后迟到帧不能发布', async (reason) => {
    const work = pending();
    const h = setup(vi.fn((_id: number) => work.promise));
    const starting = h.projection.start(42);
    await Promise.resolve();
    expect(h.capture).toHaveBeenCalledTimes(1);
    if (reason === 'stop') h.projection.stop();
    else h.setLesson('lesson-2');
    work.resolve(frame);
    expect((await starting).ok).toBe(false);
    expect(h.publish).not.toHaveBeenCalled();
    expect(h.projection.displayId).toBeUndefined();
  });
  it('没有课堂不采集，权限失败停止且不发布空画面冒充成功', async () => {
    const h = setup(vi.fn((_id: number) => Promise.reject(new Error('需要录屏权限'))));
    h.setLesson(undefined);
    expect((await h.projection.start(42)).ok).toBe(false);
    expect(h.capture).not.toHaveBeenCalled();
    h.setLesson('lesson-1');
    expect(await h.projection.start(42)).toEqual({ ok: false, error: '需要录屏权限' });
    expect(h.publish).not.toHaveBeenCalled();
    expect(h.failed).toHaveBeenCalledWith('需要录屏权限');
  });
  it('停止投屏取消正在上传的云帧，上传结束也不会安排下一帧', async () => {
    vi.useFakeTimers();
    let sent!: () => void;
    const pending = new Promise<{ ok: true }>((resolve) => (sent = () => resolve({ ok: true })));
    const publish = vi.fn((_frame: ScreenFrame, _lesson: string, _signal: AbortSignal) => pending);
    const h = setup(undefined, publish);
    const started = h.projection.start(42);
    await vi.advanceTimersByTimeAsync(0);
    const signal = publish.mock.calls[0]?.[2];
    expect(signal?.aborted).toBe(false);
    h.projection.stop();
    expect(signal?.aborted).toBe(true);
    sent();
    expect((await started).ok).toBe(false);
    await vi.advanceTimersByTimeAsync(5000);
    expect(publish).toHaveBeenCalledTimes(1);
    expect(h.failed).not.toHaveBeenCalled();
  });
});

it('停止后立即重启也等旧采集结束，旧帧不混入新来源', async () => {
  const jobs: ReturnType<typeof pending>[] = [];
  const capture = vi.fn((_id: number) => {
    const work = pending();
    jobs.push(work);
    return work.promise;
  });
  const h = setup(capture);
  const first = h.projection.start(1);
  await Promise.resolve();
  h.projection.stop();
  const second = h.projection.start(2);
  await Promise.resolve();
  expect(capture).toHaveBeenCalledTimes(1);
  jobs[0]!.resolve(frame);
  expect((await first).ok).toBe(false);
  await Promise.resolve();
  expect(capture).toHaveBeenCalledTimes(2);
  jobs[1]!.resolve(frame);
  expect((await second).ok).toBe(true);
  expect(h.publish).toHaveBeenCalledTimes(1);
  h.projection.stop();
});
