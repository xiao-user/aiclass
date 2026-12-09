import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { captureEditorAnchor, capturePixels } from '../src/shared/capture';
import { FileStore, imageDimensions } from '../src/main/hub/store/file-store';

describe('百分比截图选区', () => {
  it('按原图像素裁剪，不依赖显示缩放；向外取整不漏边缘', () => {
    expect(capturePixels({ x: 25, y: 20, width: 50, height: 40 }, 3840, 2160)).toEqual({
      x: 960,
      y: 432,
      width: 1920,
      height: 864,
    });
    expect(capturePixels({ x: 0.1, y: 0.1, width: 50, height: 50 }, 101, 101)).toEqual({
      x: 0,
      y: 0,
      width: 51,
      height: 51,
    });
  });
  it('拒绝越界、非数值、零宽及过小区域', () => {
    for (const rect of [
      null,
      {},
      { x: -1, y: 0, width: 20, height: 20 },
      { x: 95, y: 0, width: 20, height: 20 },
      { x: 0, y: 0, width: 0, height: 30 },
      { x: 0, y: NaN, width: 20, height: 20 },
      { x: 0, y: 0, width: 1, height: 1 },
    ])
      expect(capturePixels(rect, 100, 100)).toBeUndefined();
  });
  it('浮层锚点按固定参考高度锁定方位，切换题型不跳边', () => {
    const rightTop = captureEditorAnchor({ x: 10, y: 15, width: 35, height: 30 }, 1920, 1080, 1);
    expect(rightTop.side).toBe('right');
    expect(rightTop.top).toBeDefined();

    const rightNearBottom = captureEditorAnchor({ x: 10, y: 78, width: 35, height: 18 }, 1920, 1080, 1);
    expect(rightNearBottom.side).toBe('right');
    expect(rightNearBottom.bottom).toBe(16);

    const wideLower = captureEditorAnchor({ x: 10, y: 55, width: 80, height: 22 }, 1920, 1080, 1);
    expect(wideLower.side).toBe('top');
    expect(wideLower.bottom).toBeGreaterThan(0);

    const wideUpper = captureEditorAnchor({ x: 10, y: 8, width: 80, height: 22 }, 1920, 1080, 1);
    expect(wideUpper.side).toBe('bottom');
    expect(wideUpper.top).toBeGreaterThan(0);

    const fullscreen = captureEditorAnchor({ x: 1, y: 1, width: 98, height: 96 }, 1920, 1080, 1);
    expect(fullscreen.side).toBe('overlay');
    expect(fullscreen.bottom).toBe(16);
  });
});

describe('FileStore 内存热缓存与图片头尺寸解析', () => {
  it('O(1) 解析 PNG 与 JPEG 尺寸，无需整图解码', () => {
    const png = Buffer.alloc(24);
    png.set([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 0);
    png.writeUInt32BE(640, 16);
    png.writeUInt32BE(360, 20);
    expect(imageDimensions(png)).toEqual({ width: 640, height: 360 });

    const jpeg = Buffer.from([
      0xff, 0xd8, 0xff, 0xc0, 0x00, 0x11, 0x08, 0x01, 0x68, 0x02, 0x80, 0x03, 0x01, 0x11, 0x00,
    ]);
    expect(imageDimensions(jpeg)).toEqual({ width: 640, height: 360 });
  });

  it('putFast 立即命中内存缓存并在后台落盘', async () => {
    const dir = mkdtempSync(join(tmpdir(), 'aiclass-filestore-'));
    try {
      const store = new FileStore(dir);
      const bytes = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3, 4]);
      const { url, written } = store.putFast(bytes, 'png');
      expect(await store.hasAsync(url)).toBe(true);
      expect((await store.getAsync(url))?.bytes).toEqual(bytes);
      await written;
      const fresh = new FileStore(dir);
      expect(await fresh.hasAsync(url)).toBe(true);
      expect((await fresh.getAsync(url))?.bytes).toEqual(bytes);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});
