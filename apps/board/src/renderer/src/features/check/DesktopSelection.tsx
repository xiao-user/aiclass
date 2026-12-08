import { useCallback, useEffect, useRef, type PointerEvent as ReactPointerEvent } from 'react';
import type { CaptureSelection } from '../../../../shared/capture';

type Handle = 'nw' | 'n' | 'ne' | 'e' | 'se' | 's' | 'sw' | 'w' | 'move' | 'create';

const HANDLES: readonly { readonly id: Exclude<Handle, 'move' | 'create'>; readonly label: string }[] = [
  { id: 'nw', label: '调整左上角' },
  { id: 'n', label: '调整上边' },
  { id: 'ne', label: '调整右上角' },
  { id: 'e', label: '调整右边' },
  { id: 'se', label: '调整右下角' },
  { id: 's', label: '调整下边' },
  { id: 'sw', label: '调整左下角' },
  { id: 'w', label: '调整左边' },
];

const MIN_PERCENT = 0.8;

function clamp(value: number, min: number, max: number): number {
  return Math.max(min, Math.min(max, value));
}

function normalize(x1: number, y1: number, x2: number, y2: number): CaptureSelection {
  const left = clamp(Math.min(x1, x2), 0, 100);
  const top = clamp(Math.min(y1, y2), 0, 100);
  const right = clamp(Math.max(x1, x2), 0, 100);
  const bottom = clamp(Math.max(y1, y2), 0, 100);
  return { x: left, y: top, width: right - left, height: bottom - top };
}

function applyDrag(
  mode: Handle,
  origin: CaptureSelection,
  startX: number,
  startY: number,
  currentX: number,
  currentY: number,
): CaptureSelection {
  if (mode === 'create') return normalize(startX, startY, currentX, currentY);
  const dx = currentX - startX;
  const dy = currentY - startY;
  if (mode === 'move') {
    return {
      x: clamp(origin.x + dx, 0, 100 - origin.width),
      y: clamp(origin.y + dy, 0, 100 - origin.height),
      width: origin.width,
      height: origin.height,
    };
  }
  let left = origin.x;
  let top = origin.y;
  let right = origin.x + origin.width;
  let bottom = origin.y + origin.height;
  if (mode.includes('w')) left = clamp(origin.x + dx, 0, right - MIN_PERCENT);
  if (mode.includes('e')) right = clamp(origin.x + origin.width + dx, left + MIN_PERCENT, 100);
  if (mode.includes('n')) top = clamp(origin.y + dy, 0, bottom - MIN_PERCENT);
  if (mode.includes('s')) bottom = clamp(origin.y + origin.height + dy, top + MIN_PERCENT, 100);
  return { x: left, y: top, width: right - left, height: bottom - top };
}

export function DesktopSelection({
  selection,
  disabled,
  frameSize,
  onComplete,
  onLiveChange,
}: {
  readonly selection: CaptureSelection | null;
  readonly disabled: boolean;
  readonly frameSize?: { readonly width: number; readonly height: number } | null;
  readonly onComplete: (value: CaptureSelection) => void;
  readonly onLiveChange?: (value: CaptureSelection | null) => void;
}) {
  const stageRef = useRef<HTMLDivElement>(null);
  const sizeRef = useRef<HTMLSpanElement>(null);
  const rafRef = useRef(0);
  const dragRef = useRef<{
    pointerId: number;
    mode: Handle;
    startX: number;
    startY: number;
    origin: CaptureSelection;
    rect: DOMRect;
    current: CaptureSelection;
    moved: boolean;
  } | null>(null);

  const paintSelection = useCallback(
    (value: CaptureSelection | null) => {
      const stage = stageRef.current;
      if (!stage) return;
      if (!value || value.width <= 0 || value.height <= 0) {
        stage.dataset['hasSelection'] = 'false';
        return;
      }
      stage.dataset['hasSelection'] = 'true';
      stage.style.setProperty('--sel-x', `${value.x}%`);
      stage.style.setProperty('--sel-y', `${value.y}%`);
      stage.style.setProperty('--sel-w', `${value.width}%`);
      stage.style.setProperty('--sel-h', `${value.height}%`);
      stage.style.setProperty('--sel-r', `${value.x + value.width}%`);
      stage.style.setProperty('--sel-b', `${value.y + value.height}%`);
      if (sizeRef.current) {
        const pxW = frameSize
          ? Math.round((value.width * frameSize.width) / 100)
          : Math.round((value.width * innerWidth) / 100);
        const pxH = frameSize
          ? Math.round((value.height * frameSize.height) / 100)
          : Math.round((value.height * innerHeight) / 100);
        sizeRef.current.textContent = `${pxW} × ${pxH}`;
      }
    },
    [frameSize],
  );

  useEffect(() => {
    if (!dragRef.current) paintSelection(selection);
  }, [selection, paintSelection]);

  useEffect(() => () => cancelAnimationFrame(rafRef.current), []);

  const beginDrag = (event: ReactPointerEvent<HTMLElement>, mode: Handle) => {
    if (disabled || event.button !== 0) return;
    const stage = stageRef.current;
    if (!stage) return;
    event.preventDefault();
    event.stopPropagation();
    const rect = stage.getBoundingClientRect();
    if (rect.width <= 0 || rect.height <= 0) return;
    const startX = clamp(((event.clientX - rect.left) / rect.width) * 100, 0, 100);
    const startY = clamp(((event.clientY - rect.top) / rect.height) * 100, 0, 100);
    const origin = selection ?? { x: startX, y: startY, width: 0, height: 0 };
    const initial = mode === 'create' ? { x: startX, y: startY, width: 0, height: 0 } : origin;
    dragRef.current = {
      pointerId: event.pointerId,
      mode,
      startX,
      startY,
      origin,
      rect,
      current: initial,
      moved: mode !== 'create',
    };
    stage.setPointerCapture(event.pointerId);
    stage.dataset['dragging'] = 'true';
    paintSelection(initial);
  };

  const onPointerMove = (event: ReactPointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag || drag.pointerId !== event.pointerId) return;
    const currentX = clamp(((event.clientX - drag.rect.left) / drag.rect.width) * 100, 0, 100);
    const currentY = clamp(((event.clientY - drag.rect.top) / drag.rect.height) * 100, 0, 100);
    const next = applyDrag(drag.mode, drag.origin, drag.startX, drag.startY, currentX, currentY);
    drag.current = next;
    drag.moved = true;
    cancelAnimationFrame(rafRef.current);
    rafRef.current = requestAnimationFrame(() => {
      paintSelection(next);
      onLiveChange?.(next);
    });
  };

  const finishDrag = (event: ReactPointerEvent<HTMLDivElement>) => {
    const drag = dragRef.current;
    if (!drag || drag.pointerId !== event.pointerId) return;
    dragRef.current = null;
    cancelAnimationFrame(rafRef.current);
    const stage = stageRef.current;
    if (stage) {
      if (stage.hasPointerCapture(event.pointerId)) stage.releasePointerCapture(event.pointerId);
      stage.dataset['dragging'] = 'false';
    }
    const { current, rect } = drag;
    const pxWidth = (current.width * rect.width) / 100;
    const pxHeight = (current.height * rect.height) / 100;
    if (pxWidth >= 16 && pxHeight >= 16) {
      paintSelection(current);
      onComplete(current);
    } else {
      paintSelection(selection);
      onLiveChange?.(selection);
    }
  };

  return (
    <div
      ref={stageRef}
      className="capture-stage capture-desktop"
      aria-label="当前桌面选区"
      data-has-selection={selection ? 'true' : 'false'}
      data-disabled={disabled ? 'true' : 'false'}
      onPointerDown={(event) => beginDrag(event, 'create')}
      onPointerMove={onPointerMove}
      onPointerUp={finishDrag}
      onPointerCancel={finishDrag}
    >
      <div className="capture-shade capture-shade-full" aria-hidden="true" />
      <div className="capture-shade capture-shade-top" aria-hidden="true" />
      <div className="capture-shade capture-shade-bottom" aria-hidden="true" />
      <div className="capture-shade capture-shade-left" aria-hidden="true" />
      <div className="capture-shade capture-shade-right" aria-hidden="true" />
      <div className="capture-selection-box" aria-label="题目选区" onPointerDown={(event) => beginDrag(event, 'move')}>
        <span ref={sizeRef} className="capture-size-badge" aria-hidden="true" />
        {HANDLES.map((handle) => (
          <span
            key={handle.id}
            className={`capture-handle capture-handle-${handle.id}`}
            aria-label={handle.label}
            onPointerDown={(event) => beginDrag(event, handle.id)}
          />
        ))}
      </div>
    </div>
  );
}
