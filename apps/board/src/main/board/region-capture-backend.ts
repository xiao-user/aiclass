import { assertCapturePlatform } from '../../shared/capture-platform';
import type { CaptureSelection } from '../../shared/capture';
import { captureRegion } from './region-capture';
import { captureWindowsRegion, type WindowsCaptureDisplay, type WindowsCaptureIO } from './windows-region-capture';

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

export function captureRegionForPlatform(request: CaptureRequest): Promise<Buffer> {
  assertCapturePlatform(request.platform, request.systemVersion);
  return request.platform === 'win32'
    ? captureWindowsRegion(request.display, request.region, request.windows, request.signal)
    : captureRegion(request.helper, request.display.id, request.excludedPid, request.region, request.signal);
}
