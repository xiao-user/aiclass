export interface CaptureSelection {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}

export type CaptureAnchorSide = 'right' | 'left' | 'bottom' | 'top' | 'overlay';

export interface CaptureAnchor {
  readonly side: CaptureAnchorSide;
  readonly left: number;
  readonly width: number;
  readonly top?: number;
  readonly bottom?: number;
  readonly maxHeight: number;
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

export function captureEditorAnchor(
  selection: CaptureSelection | null,
  viewportW: number,
  viewportH: number,
  mm: number,
): CaptureAnchor {
  const margin = Math.round(16 * mm);
  const gap = Math.round(12 * mm);
  const maxWidth = Math.max(240, viewportW - margin * 2);
  const width = Math.min(maxWidth, Math.round(620 * mm));
  const maxAvailH = Math.max(200, viewportH - margin * 2);
  const refH = Math.min(maxAvailH, Math.round(380 * mm));

  if (!selection) {
    const bottom = Math.round(Math.max(margin, (viewportH - refH) / 2));
    return {
      side: 'overlay',
      left: Math.round(Math.max(margin, (viewportW - width) / 2)),
      bottom,
      width,
      maxHeight: Math.max(120, Math.min(maxAvailH, viewportH - bottom - margin)),
    };
  }

  const selLeft = (selection.x * viewportW) / 100;
  const selTop = (selection.y * viewportH) / 100;
  const selRight = selLeft + (selection.width * viewportW) / 100;
  const selBottom = selTop + (selection.height * viewportH) / 100;

  const placeBeside = (side: 'right' | 'left', left: number): CaptureAnchor => {
    const pinnedTop = Math.round(Math.max(margin, selTop));
    if (pinnedTop + refH <= viewportH - margin) {
      return {
        side,
        left: Math.round(left),
        top: pinnedTop,
        width,
        maxHeight: Math.max(120, Math.min(maxAvailH, viewportH - pinnedTop - margin)),
      };
    }
    return {
      side,
      left: Math.round(left),
      bottom: margin,
      width,
      maxHeight: maxAvailH,
    };
  };

  if (selRight + gap + width <= viewportW - margin) return placeBeside('right', selRight + gap);
  if (selLeft - gap - width >= margin) return placeBeside('left', selLeft - gap - width);

  const belowSpace = viewportH - margin - (selBottom + gap);
  const aboveSpace = selTop - gap - margin;
  const minStackH = Math.min(refH, Math.round(280 * mm));
  const centeredLeft = Math.round(Math.max(margin, Math.min(selLeft, viewportW - width - margin)));

  if (belowSpace >= minStackH && belowSpace >= aboveSpace) {
    const top = Math.round(selBottom + gap);
    return {
      side: 'bottom',
      left: centeredLeft,
      top,
      width,
      maxHeight: Math.max(120, Math.min(maxAvailH, viewportH - top - margin)),
    };
  }
  if (aboveSpace >= minStackH) {
    const bottom = Math.round(viewportH - selTop + gap);
    return {
      side: 'top',
      left: centeredLeft,
      bottom,
      width,
      maxHeight: Math.max(120, Math.min(maxAvailH, viewportH - bottom - margin)),
    };
  }
  return {
    side: 'overlay',
    left: Math.round(Math.max(margin, (viewportW - width) / 2)),
    bottom: margin,
    width,
    maxHeight: maxAvailH,
  };
}
