import type { CaptureSelection } from '../../shared/capture';
import { capturePixels } from '../../shared/capture';
import type { CapturedFrame } from './region-capture';

interface CaptureImage {
  isEmpty(): boolean;
  getSize(): { width: number; height: number };
  crop(rect: CaptureSelection): { toPNG(): Buffer };
  toJPEG?(quality: number): Buffer;
  toPNG?(): Buffer;
}
interface ScreenSource {
  readonly display_id: string;
  readonly thumbnail: CaptureImage;
}
export interface WindowsCaptureDisplay {
  readonly id: number;
  readonly size: { readonly width: number; readonly height: number };
  readonly scaleFactor: number;
  readonly bounds?: { readonly x: number; readonly y: number; readonly width: number; readonly height: number };
  readonly physicalBounds?: { readonly x: number; readonly y: number; readonly width: number; readonly height: number };
}
export interface WindowsCaptureIO {
  excluded(): boolean;
  nativeFrame?(
    rect: { readonly x: number; readonly y: number; readonly width: number; readonly height: number },
    signal?: AbortSignal,
  ): Promise<CapturedFrame | undefined>;
  sources(options: {
    types: ['screen'];
    thumbnailSize: { width: number; height: number };
  }): Promise<readonly ScreenSource[]>;
}

export async function captureWindowsFrame(
  display: WindowsCaptureDisplay,
  io: WindowsCaptureIO,
  signal?: AbortSignal,
): Promise<CapturedFrame> {
  signal?.throwIfAborted();
  if (!io.excluded()) throw new Error('截图工具窗口未能从采集中排除，请重新打开截屏');
  const { width, height } = display.size;
  const scale = display.scaleFactor;
  if (![width, height, scale].every((value) => Number.isFinite(value) && value > 0))
    throw new Error('选区或显示器尺寸无效');
  if (io.nativeFrame) {
    const physical = display.physicalBounds ?? {
      x: Math.round((display.bounds?.x ?? 0) * scale),
      y: Math.round((display.bounds?.y ?? 0) * scale),
      width: Math.round(width * scale),
      height: Math.round(height * scale),
    };
    if (physical.width >= 8 && physical.height >= 8) {
      try {
        const fast = await io.nativeFrame(physical, signal);
        signal?.throwIfAborted();
        if (fast && fast.bytes.length > 0 && fast.width >= 8 && fast.height >= 8) {
          if (!io.excluded()) throw new Error('截图工具窗口状态已变化，请重新截屏');
          return fast;
        }
      } catch (error) {
        if (signal?.aborted) throw error;
      }
    }
  }
  const sources = await io.sources({
    types: ['screen'],
    thumbnailSize: {
      width: Math.round(width * scale),
      height: Math.round(height * scale),
    },
  });
  signal?.throwIfAborted();
  if (!io.excluded()) throw new Error('截图工具窗口状态已变化，请重新截屏');
  const matched =
    sources.find((source) => source.display_id === String(display.id)) ??
    (sources.length === 1 && sources[0]?.display_id === '' ? sources[0] : undefined);
  const image = matched?.thumbnail;
  if (!image || image.isEmpty()) throw new Error('无法读取来源显示器，请重新选择屏幕');
  const size = image.getSize();
  if (size.width < 8 || size.height < 8) throw new Error('无法读取来源显示器，请重新选择屏幕');
  const jpeg = image.toJPEG?.(94);
  const bytes =
    jpeg && jpeg.length > 0 ? jpeg : image.toPNG ? image.toPNG() : image.crop({ x: 0, y: 0, ...size }).toPNG();
  const mime = jpeg && jpeg.length > 0 ? 'image/jpeg' : 'image/png';
  if (bytes.length > 64 * 1024 * 1024) throw new Error('屏幕画面过大，请重试');
  return { bytes, mime, width: size.width, height: size.height };
}

export async function captureWindowsRegion(
  display: WindowsCaptureDisplay,
  region: CaptureSelection,
  io: WindowsCaptureIO,
  signal?: AbortSignal,
): Promise<Buffer> {
  signal?.throwIfAborted();
  if (!io.excluded()) throw new Error('截图工具窗口未能从采集中排除，请重新打开截屏');
  const { width, height } = display.size;
  const scale = display.scaleFactor;
  if (
    ![width, height, scale].every((value) => Number.isFinite(value) && value > 0) ||
    !capturePixels(region, width * scale, height * scale)
  )
    throw new Error('选区或显示器尺寸无效');
  const sources = await io.sources({
    types: ['screen'],
    thumbnailSize: {
      width: Math.round(width * scale),
      height: Math.round(height * scale),
    },
  });
  signal?.throwIfAborted();
  if (!io.excluded()) throw new Error('截图工具窗口状态已变化，请重新截屏');
  const matched =
    sources.find((source) => source.display_id === String(display.id)) ??
    (sources.length === 1 && sources[0]?.display_id === '' ? sources[0] : undefined);
  const image = matched?.thumbnail;
  if (!image || image.isEmpty()) throw new Error('无法读取来源显示器，请重新选择屏幕');
  const size = image.getSize();
  const rect = capturePixels(region, size.width, size.height);
  if (!rect) throw new Error('选区太小或超出屏幕，请重新框选');
  const png = image.crop(rect).toPNG();
  if (png.length > 32 * 1024 * 1024) throw new Error('截图过大，请缩小选区后重试');
  return png;
}
