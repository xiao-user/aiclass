import type { ToolbarOrientation } from '../../shared/commands';

export interface Bounds {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}
export function captureEditorBounds(
  work: Bounds,
  display: Bounds,
  region: import('../../shared/capture').CaptureSelection,
  mm: number,
  contentHeight = work.height,
): Bounds {
  const margin = Math.round(16 * mm);
  const safe = {
    x: work.x + margin,
    y: work.y + margin,
    width: Math.max(1, work.width - margin * 2),
    height: Math.max(1, work.height - margin * 2),
  };
  const width = Math.min(safe.width, Math.round(480 * mm));
  const height = Math.min(safe.height, Math.ceil(contentHeight));
  const left = display.x + (display.width * region.x) / 100;
  const right = left + (display.width * region.width) / 100;
  const gap = Math.round(12 * mm);
  const x =
    right + gap + width <= safe.x + safe.width
      ? right + gap
      : left - gap - width >= safe.x
        ? left - gap - width
        : right + gap;
  return fitBounds(
    { x: Math.round(x), y: Math.round(display.y + (display.height * region.y) / 100), width, height },
    safe,
  );
}
export function fitBounds(bounds: Bounds, work: Bounds): Bounds {
  const width = Math.min(Math.max(1, bounds.width), work.width);
  const height = Math.min(Math.max(1, bounds.height), work.height);
  return {
    x: Math.max(work.x, Math.min(bounds.x, work.x + work.width - width)),
    y: Math.max(work.y, Math.min(bounds.y, work.y + work.height - height)),
    width,
    height,
  };
}
export function windowedBounds(work: Bounds, previous?: Bounds): Bounds {
  const width = Math.min(previous?.width ?? 1280, Math.round(work.width * 0.85));
  const height = Math.min(previous?.height ?? 820, Math.round(work.height * 0.85));
  return fitBounds(
    {
      x: Math.round(work.x + (work.width - width) / 2),
      y: Math.round(work.y + (work.height - height) / 2),
      width,
      height,
    },
    work,
  );
}
export function toolbarBounds(
  work: Bounds,
  mm: number,
  previous?: Bounds,
  orientation: ToolbarOrientation = 'horizontal',
): Bounds {
  const vertical = orientation === 'vertical';
  const width = Math.round(Math.min(work.width, vertical ? Math.max(112, 128 * mm) : Math.max(620, 1040 * mm)));
  const height = Math.round(Math.min(work.height, vertical ? 620 * mm : Math.max(80, 80 * mm)));
  return fitBounds(
    {
      x: previous?.x ?? (vertical ? work.x + work.width - width - 16 : Math.round(work.x + (work.width - width) / 2)),
      y: previous?.y ?? Math.round(work.y + work.height - height - 16),
      width,
      height,
    },
    work,
  );
}

export function toolbarPresentationBounds(
  work: Bounds,
  mm: number,
  base: Bounds,
  presentation: 'bar' | 'folded',
  orientation: ToolbarOrientation = 'horizontal',
): Bounds {
  if (presentation === 'bar') return fitBounds(base, work);
  const vertical = orientation === 'vertical';
  const width = vertical ? base.width : Math.min(base.width, Math.round(200 * mm));
  const height = Math.min(base.height, Math.round((vertical ? 96 : 64) * mm));
  return fitBounds(
    { x: base.x + Math.round((base.width - width) / 2), y: base.y + base.height - height, width, height },
    work,
  );
}

export function toolbarPopupBounds(
  work: Bounds,
  anchor: Bounds,
  mm: number,
  trigger?: number,
  contentHeight?: number,
  orientation: ToolbarOrientation = 'horizontal',
): Bounds {
  const gap = Math.round(4 * mm);
  const width = Math.min(work.width, Math.round(480 * mm));
  const desiredHeight = contentHeight ?? work.height;
  if (orientation === 'vertical') {
    const left = anchor.x - gap - work.x;
    const right = work.x + work.width - (anchor.x + anchor.width + gap);
    return fitBounds(
      {
        x: left >= width || left >= right ? anchor.x - gap - width : anchor.x + anchor.width + gap,
        y: Math.round(anchor.y + anchor.height * (trigger ?? 0.5) - Math.min(desiredHeight, work.height) / 2),
        width,
        height: desiredHeight,
      },
      work,
    );
  }
  const top = anchor.y;
  const bottom = anchor.y + anchor.height;
  const above = Math.max(0, top - work.y - gap);
  const below = Math.max(0, work.y + work.height - bottom - gap);
  const placeAbove = above >= desiredHeight || above >= below;
  const height = Math.max(1, Math.min(desiredHeight, placeAbove ? above : below));
  return fitBounds(
    {
      x: Math.round(
        trigger === undefined
          ? anchor.x + anchor.width - 72 * mm - width
          : anchor.x + anchor.width * trigger - width / 2,
      ),
      y: placeAbove ? top - gap - height : bottom + gap,
      width,
      height,
    },
    work,
  );
}
