import { assertCapturePlatform } from '../../shared/capture-platform';
import type { CaptureSelection } from '../../shared/capture';
import { captureMacFrameOneShot, captureRegion, type CapturedFrame, type MacCaptureDaemon } from './region-capture';
import {
  captureWindowsFrame,
  captureWindowsRegion,
  type WindowsCaptureDisplay,
  type WindowsCaptureIO,
} from './windows-region-capture';

interface CaptureRequest {
  readonly platform: string;
  readonly systemVersion: string;
  readonly display: WindowsCaptureDisplay;
  readonly region: CaptureSelection;
  readonly signal?: AbortSignal;
  readonly helper: string;
  readonly excludedPid: number;
  readonly windows: WindowsCaptureIO;
}

interface FrameCaptureRequest {
  readonly platform: string;
  readonly systemVersion: string;
  readonly display: WindowsCaptureDisplay;
  readonly signal?: AbortSignal;
  readonly helper: string;
  readonly daemon?: MacCaptureDaemon;
  readonly excludedPid: number;
  readonly windows: WindowsCaptureIO;
  readonly parseDimensions?: (bytes: Buffer) => { readonly width: number; readonly height: number } | undefined;
}

export function captureRegionForPlatform(request: CaptureRequest): Promise<Buffer> {
  assertCapturePlatform(request.platform, request.systemVersion);
  return request.platform === 'win32'
    ? captureWindowsRegion(request.display, request.region, request.windows, request.signal)
    : captureRegion(request.helper, request.display.id, request.excludedPid, request.region, request.signal);
}

export async function captureFrameForPlatform(request: FrameCaptureRequest): Promise<CapturedFrame> {
  assertCapturePlatform(request.platform, request.systemVersion);
  if (request.platform === 'win32') return captureWindowsFrame(request.display, request.windows, request.signal);
  if (request.daemon) {
    try {
      return await request.daemon.captureFrame(request.display.id, request.excludedPid, request.signal);
    } catch (error) {
      if (request.signal?.aborted) throw error;
    }
  }
  const bytes = await captureMacFrameOneShot(request.helper, request.display.id, request.excludedPid, request.signal);
  const size = request.parseDimensions?.(bytes) ?? {
    width: Math.round(request.display.size.width * request.display.scaleFactor),
    height: Math.round(request.display.size.height * request.display.scaleFactor),
  };
  const isPng = bytes.length >= 4 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47;
  return { bytes, mime: isPng ? 'image/png' : 'image/jpeg', width: size.width, height: size.height };
}
