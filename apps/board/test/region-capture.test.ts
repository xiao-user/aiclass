import { describe, expect, it, vi } from 'vitest';

const runner = vi.hoisted(() => vi.fn());
vi.mock('node:child_process', () => ({ execFile: runner }));
import { captureRegion } from '../src/main/board/region-capture';

describe('无闪烁区域采集', () => {
  it('会话关闭时通过标准 AbortSignal 终止辅助进程', async () => {
    const abort = new AbortController();
    runner.mockImplementation(
      (_file, _args, options: { signal: AbortSignal }, callback: (err: Error, out: Buffer, stderr: Buffer) => void) => {
        options.signal.addEventListener(
          'abort',
          () => callback(new Error('aborted'), Buffer.alloc(0), Buffer.alloc(0)),
          { once: true },
        );
      },
    );
    const result = captureRegion(
      '/native/screen-capture',
      41,
      1234,
      { x: 10, y: 20, width: 30, height: 40 },
      abort.signal,
    );
    abort.abort();
    await expect(result).rejects.toThrow();
    expect(runner).toHaveBeenLastCalledWith(
      expect.any(String),
      expect.any(Array),
      expect.objectContaining({ signal: abort.signal }),
      expect.any(Function),
    );
  });
  it('用来源屏幕和本进程 PID 排除遮罩窗，只有区域结果通过标准输出返回', async () => {
    const image = Buffer.from('png fixture');
    runner.mockImplementation((_file, _args, _options, callback: (err: null, out: Buffer, stderr: Buffer) => void) => {
      callback(null, image, Buffer.alloc(0));
    });
    expect(await captureRegion('/native/screen-capture', 41, 1234, { x: 10, y: 20, width: 30, height: 40 })).toBe(
      image,
    );
    expect(runner).toHaveBeenLastCalledWith(
      '/native/screen-capture',
      ['41', '1234', '10', '20', '30', '40'],
      expect.objectContaining({ encoding: 'buffer', timeout: 15_000 }),
      expect.any(Function),
    );
  });
  it('授权或来源屏幕失败时保留原生错误，不静默退回隐藏窗口截图', async () => {
    runner.mockImplementation((_file, _args, _options, callback: (err: Error, out: Buffer, stderr: Buffer) => void) => {
      callback(new Error('exit 1'), Buffer.alloc(0), Buffer.from('来源显示器已断开'));
    });
    await expect(
      captureRegion('/native/screen-capture', 41, 1234, { x: 10, y: 20, width: 30, height: 40 }),
    ).rejects.toThrow('来源显示器已断开');
  });
});
