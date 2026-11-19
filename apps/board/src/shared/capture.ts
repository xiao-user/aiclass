export interface CaptureSelection {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}

export function capturePixels(value: unknown, width: number, height: number): CaptureSelection | undefined {
  if (!value || typeof value !== 'object') return undefined;
  const rect = value as CaptureSelection;
  if (
    ![rect.x, rect.y, rect.width, rect.height].every(Number.isFinite) ||
    rect.x < 0 ||
    rect.y < 0 ||
    rect.width <= 0 ||
    rect.height <= 0 ||
    rect.x + rect.width > 100.000001 ||
    rect.y + rect.height > 100.000001
  )
    return undefined;
  const x = Math.floor((rect.x * width) / 100);
  const y = Math.floor((rect.y * height) / 100);
  const right = Math.min(width, Math.ceil(((rect.x + rect.width) * width) / 100));
  const bottom = Math.min(height, Math.ceil(((rect.y + rect.height) * height) / 100));
  return right - x >= 8 && bottom - y >= 8 ? { x, y, width: right - x, height: bottom - y } : undefined;
}
