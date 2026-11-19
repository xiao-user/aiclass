export interface CanvasImage {
  readonly svg: string;
  readonly width: number;
  readonly height: number;
}
export interface CanvasDelivery extends CanvasImage {
  readonly id: string;
  readonly scope: string;
}
export function parseCanvasImage(value: unknown): CanvasImage | undefined {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return undefined;
  const image = value as Record<string, unknown>;
  return typeof image['svg'] === 'string' &&
    image['svg'].length > 0 &&
    image['svg'].length <= 500_000 &&
    typeof image['width'] === 'number' &&
    Number.isFinite(image['width']) &&
    image['width'] > 0 &&
    image['width'] <= 8000 &&
    typeof image['height'] === 'number' &&
    Number.isFinite(image['height']) &&
    image['height'] > 0 &&
    image['height'] <= 8000
    ? { svg: image['svg'], width: image['width'], height: image['height'] }
    : undefined;
}
