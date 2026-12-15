import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { resolveUpdateFeedUrl } from '../src/main/auto-update';
import { captureWindowsFrame } from '../src/main/board/windows-region-capture';
import { recordGpuCrash, shouldDisableHardwareAcceleration } from '../src/main/gpu-fallback';

const tempDirs: string[] = [];

function tempFile(name: string): string {
  const dir = mkdtempSync(join(tmpdir(), 'aiclass-win-opt-'));
  tempDirs.push(dir);
  return join(dir, name);
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

describe('Windows GPU 崩溃自愈降级', () => {
  it('60 秒内连续两次 GPU 崩溃自动开启软渲染，30 天后自动重试硬件加速', () => {
    const file = tempFile('gpu-fallback.json');
    expect(shouldDisableHardwareAcceleration(file, 1_000)).toBe(false);

    const first = recordGpuCrash(file, 10_000);
    expect(first).toEqual({ fallbackActivated: false, recentCrashes: 1 });
    expect(shouldDisableHardwareAcceleration(file, 10_500)).toBe(false);

    const second = recordGpuCrash(file, 45_000);
    expect(second).toEqual({ fallbackActivated: true, recentCrashes: 2 });
    expect(shouldDisableHardwareAcceleration(file, 50_000)).toBe(true);

    const after31Days = 45_000 + 31 * 24 * 60 * 60 * 1000;
    expect(shouldDisableHardwareAcceleration(file, after31Days)).toBe(false);
  });

  it('超过 60 秒的偶发崩溃不误触发降级', () => {
    const file = tempFile('gpu-fallback.json');
    expect(recordGpuCrash(file, 1_000).fallbackActivated).toBe(false);
    expect(recordGpuCrash(file, 100_000)).toEqual({ fallbackActivated: false, recentCrashes: 1 });
    expect(shouldDisableHardwareAcceleration(file, 100_100)).toBe(false);
  });
});

describe('静默自动更新源地址解析', () => {
  it('优先使用显式更新源，其次从云课堂地址推导 /releases/board/', () => {
    expect(
      resolveUpdateFeedUrl({ explicitUrl: 'https://cdn.example.com/board', classroomOrigin: 'https://a.test' }),
    ).toBe('https://cdn.example.com/board/');
    expect(resolveUpdateFeedUrl({ classroomOrigin: 'https://classroom.example.com/' })).toBe(
      'https://classroom.example.com/releases/board/',
    );
    expect(resolveUpdateFeedUrl({ explicitUrl: 'not-a-url', classroomOrigin: '' })).toBeUndefined();
  });
});

describe('Windows 原生截屏加速与自动回退', () => {
  const display = {
    id: 1,
    size: { width: 1920, height: 1080 },
    scaleFactor: 1.5,
    physicalBounds: { x: 0, y: 0, width: 2880, height: 1620 },
  };

  it('优先走原生 helper 且跳过慢速 desktopCapturer', async () => {
    const sources = vi.fn();
    const nativeFrame = vi.fn().mockResolvedValue({
      bytes: Buffer.from([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]),
      mime: 'image/jpeg',
      width: 2880,
      height: 1620,
    });
    const frame = await captureWindowsFrame(display, {
      excluded: () => true,
      nativeFrame,
      sources,
    });
    expect(nativeFrame).toHaveBeenCalledWith({ x: 0, y: 0, width: 2880, height: 1620 }, undefined);
    expect(sources).not.toHaveBeenCalled();
    expect(frame.width).toBe(2880);
    expect(frame.mime).toBe('image/jpeg');
  });

  it('原生 helper 失败时无感回退到 desktopCapturer', async () => {
    const nativeFrame = vi.fn().mockRejectedValue(new Error('helper unavailable'));
    const sources = vi.fn().mockResolvedValue([
      {
        display_id: '1',
        thumbnail: {
          isEmpty: () => false,
          getSize: () => ({ width: 2880, height: 1620 }),
          crop: () => ({ toPNG: () => Buffer.from([1, 2, 3, 4]) }),
          toJPEG: () => Buffer.from([0xff, 0xd8, 0xff, 0xd9]),
        },
      },
    ]);
    const frame = await captureWindowsFrame(display, {
      excluded: () => true,
      nativeFrame,
      sources,
    });
    expect(nativeFrame).toHaveBeenCalledOnce();
    expect(sources).toHaveBeenCalledOnce();
    expect(frame.width).toBe(2880);
  });
});
