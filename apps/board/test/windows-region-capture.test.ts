import { describe, expect, it, vi } from 'vitest';
import {
  captureWindowsFrame,
  captureWindowsRegion,
  type WindowsCaptureIO,
} from '../src/main/board/windows-region-capture';
import { assertCapturePlatform } from '../src/shared/capture-platform';
import { captureRegionForPlatform } from '../src/main/board/region-capture-backend';

const display = {
  id: 42,
  size: { width: 1920, height: 1080 },
  scaleFactor: 2.5,
  bounds: { x: -1920, y: -400, width: 1920, height: 1080 },
};
const region = { x: 20, y: 20, width: 30, height: 40 };
function fixture() {
  const bytes = Buffer.from('cropped png');
  const jpeg = Buffer.from('full jpeg');
  const encode = vi.fn(() => bytes);
  const encodeJpeg = vi.fn(() => jpeg);
  const crop = vi.fn(() => ({ toPNG: encode }));
  const image = { isEmpty: () => false, getSize: () => ({ width: 1600, height: 900 }), crop, toJPEG: encodeJpeg };
  const sources = vi.fn(() =>
    Promise.resolve([
      { display_id: '1', thumbnail: image },
      { display_id: '42', thumbnail: image },
    ]),
  );
  const io = { excluded: vi.fn(() => true), sources };
  return { io, sources, image, crop, encode, encodeJpeg, bytes, jpeg };
}

describe('Windows 区域采集', () => {
  it('精确匹配副屏，DPI 用于请求尺寸，按真实缩略图像素裁剪；负坐标不混入选区', async () => {
    const h = fixture();
    expect(await captureWindowsRegion(display, region, h.io)).toBe(h.bytes);
    expect(h.sources).toHaveBeenCalledExactlyOnceWith({
      types: ['screen'],
      thumbnailSize: { width: 4800, height: 2700 },
    });
    expect(h.crop).toHaveBeenCalledExactlyOnceWith({ x: 320, y: 180, width: 480, height: 360 });
    expect(h.encode).toHaveBeenCalledOnce();
  });
  it('平台路由在 Windows 直接使用内置采集，无需 Mac 辅助程序', async () => {
    const h = fixture();
    expect(
      await captureRegionForPlatform({
        platform: 'win32',
        systemVersion: '10.0.22631',
        display,
        region,
        helper: '/does-not-exist',
        excludedPid: 1,
        windows: h.io,
      }),
    ).toBe(h.bytes);
  });
  it('来源缺失或图像为空时报错，绝不换成主屏', async () => {
    const h = fixture();
    h.sources.mockResolvedValue([{ display_id: '1', thumbnail: h.image }]);
    await expect(captureWindowsRegion(display, region, h.io)).rejects.toThrow('来源显示器');
    h.sources.mockResolvedValue([{ display_id: '42', thumbnail: { ...h.image, isEmpty: () => true } }]);
    await expect(captureWindowsRegion(display, region, h.io)).rejects.toThrow();
    expect(h.crop).not.toHaveBeenCalled();
  });
  it('窗口排除失败不采集；采集中保护失效也不保存', async () => {
    const h = fixture();
    h.io.excluded.mockReturnValue(false);
    await expect(captureWindowsRegion(display, region, h.io)).rejects.toThrow('排除');
    expect(h.sources).not.toHaveBeenCalled();
    h.io.excluded.mockReturnValueOnce(true).mockReturnValue(false);
    await expect(captureWindowsRegion(display, region, h.io)).rejects.toThrow('状态');
    expect(h.crop).not.toHaveBeenCalled();
  });
  it('取消后拒绝迟到图像；已取消或非法选区不进入采集', async () => {
    const h = fixture();
    const abort = new AbortController();
    const io: WindowsCaptureIO = {
      excluded: () => true,
      sources: async () => {
        const result = await h.sources();
        abort.abort();
        return result;
      },
    };
    await expect(captureWindowsRegion(display, region, io, abort.signal)).rejects.toThrow();
    expect(h.crop).not.toHaveBeenCalled();
    h.sources.mockClear();
    await expect(captureWindowsRegion(display, region, io, abort.signal)).rejects.toThrow();
    await expect(captureWindowsRegion(display, { ...region, width: 200 }, h.io)).rejects.toThrow();
    expect(h.sources).not.toHaveBeenCalled();
  });
  it('支持全版本 Windows 10（含 LTSC 1809/1909）和 Windows 11，拒绝 Win7 及未知平台', () => {
    for (const version of ['10.0.17763', '10.0.18363', '10.0.19041', '10.0.19045', '10.0.22631', '10.0.26100.1'])
      expect(() => assertCapturePlatform('win32', version)).not.toThrow();
    for (const version of ['6.1.7601', '10.x.19045', '', '10.0'])
      expect(() => assertCapturePlatform('win32', version)).toThrow('Windows');
    expect(() => assertCapturePlatform('linux', '6.0.0')).toThrow();
    expect(() => assertCapturePlatform('darwin', '27.2.0')).not.toThrow();
  });
  it('单屏远程桌面返回空 display_id 时可安全回退到唯一屏幕源', async () => {
    const h = fixture();
    h.sources.mockResolvedValue([{ display_id: '', thumbnail: h.image }]);
    const frame = await captureWindowsFrame(display, h.io);
    expect(frame.bytes).toBe(h.jpeg);
  });
  it('冻结帧采集在进入截屏时优先用快速 JPEG 编码并返回实际图像尺寸', async () => {
    const h = fixture();
    const frame = await captureWindowsFrame(display, h.io);
    expect(frame).toEqual({ bytes: h.jpeg, mime: 'image/jpeg', width: 1600, height: 900 });
    expect(h.encodeJpeg).toHaveBeenCalledExactlyOnceWith(94);
    expect(h.crop).not.toHaveBeenCalled();
  });
});
