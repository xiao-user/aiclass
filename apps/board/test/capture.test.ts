import { describe, expect, it } from 'vitest';
import { capturePixels } from '../src/shared/capture';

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
});
