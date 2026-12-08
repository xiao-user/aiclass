import { useEffect, useLayoutEffect, useRef, useState } from "react";

export interface Orientation {
  /** Teacher-applied rotation in degrees (any angle). Added to the captured rotation. */
  rot: number;
  flip: boolean;
}
export interface Zoom {
  s: number;
  x: number;
  y: number;
}
export const identityZoom: Zoom = { s: 1, x: 0, y: 0 };
export const MAX_ZOOM = 6;
const MIN_SOFT = 0.5;
const SNAP_DEG = 6;

/**
 * The flip is a screen-space mirror applied after rotation, so while mirrored a clockwise
 * turn on screen needs a negative rotation value. Everything user-facing is expressed in
 * on-screen (visual) degrees and converted with this sign.
 */
export const flipSign = (flip: boolean) => (flip ? -1 : 1);
export const normalizeDeg = (d: number) => ((((d + 180) % 360) + 360) % 360) - 180;

function useSize<T extends HTMLElement>() {
  const ref = useRef<T>(null);
  const [size, setSize] = useState({ w: 0, h: 0 });
  useLayoutEffect(() => {
    const el = ref.current;
    if (!el) return;
    const ro = new ResizeObserver(([e]) =>
      setSize({ w: e.contentRect.width, h: e.contentRect.height }),
    );
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  return [ref, size] as const;
}

/**
 * Renders an image "contain"-fitted to its box for any rotation. The fit uses the bounding
 * box of the rotated image, so a free angle never gets clipped.
 */
export function OrientedImage({
  src,
  rotation,
  flip,
  alt = "",
  className = "",
  animate = true,
}: {
  src: string;
  rotation: number;
  flip: boolean;
  alt?: string;
  className?: string;
  animate?: boolean;
}) {
  const [ref, box] = useSize<HTMLDivElement>();
  const [nat, setNat] = useState({ w: 3, h: 4 });
  const rad = (rotation * Math.PI) / 180;
  const c = Math.abs(Math.cos(rad));
  const sn = Math.abs(Math.sin(rad));
  const cw = nat.w * c + nat.h * sn;
  const ch = nat.w * sn + nat.h * c;
  const fit = box.w && box.h ? Math.min(box.w / cw, box.h / ch) : 0;
  return (
    <div ref={ref} className={`overflow-hidden ${className}`}>
      <img
        src={src}
        alt={alt}
        draggable={false}
        onLoad={(e) =>
          setNat({ w: e.currentTarget.naturalWidth, h: e.currentTarget.naturalHeight })
        }
        className={`absolute top-1/2 left-1/2 max-w-none select-none ${animate ? "transition-transform duration-300 ease-out" : ""}`}
        style={{
          width: nat.w * fit,
          height: nat.h * fit,
          transform: `translate(-50%, -50%) scaleX(${flip ? -1 : 1}) rotate(${rotation}deg)`,
          opacity: fit ? 1 : 0,
        }}
      />
    </div>
  );
}

/** `soft` allows pinching below 1x while the fingers are down; release springs back. */
const clampZoom = (z: Zoom, w: number, h: number, soft = false): Zoom => {
  const s = Math.min(MAX_ZOOM, Math.max(soft ? MIN_SOFT : 1, z.s));
  if (s <= 1) return { s, x: 0, y: 0 };
  const mx = ((s - 1) * w) / 2;
  const my = ((s - 1) * h) / 2;
  return { s, x: Math.max(-mx, Math.min(mx, z.x)), y: Math.max(-my, Math.min(my, z.y)) };
};

/**
 * Touch-first photo surface for the smart board, behaving like a phone gallery:
 *  - two fingers: pinch to zoom and twist to rotate to any angle, both around the fingers'
 *    midpoint; the angle snaps to the nearest 90° when released close to it
 *  - one finger: drag to pan with momentum; at 1x a horizontal swipe pages
 *  - double-tap toggles zoom; below 1x springs back
 *  - mouse: wheel zooms at the cursor, Shift+wheel rotates
 */
export function ZoomPane({
  src,
  rotation,
  flip,
  zoom,
  onZoom,
  onRotate,
  onSwipe,
  alt,
}: {
  src: string;
  /** Committed on-image rotation (captured + teacher). */
  rotation: number;
  flip: boolean;
  zoom: Zoom;
  onZoom: (z: Zoom) => void;
  /** Receives a delta in the same units as `rotation`. */
  onRotate: (delta: number) => void;
  onSwipe?: (dir: 1 | -1) => void;
  alt?: string;
}) {
  const [ref, box] = useSize<HTMLDivElement>();
  const boxRef = useRef(box);
  boxRef.current = box;
  const pointers = useRef(new Map<number, { x: number; y: number }>());
  const gesture = useRef<{
    dist: number;
    mid: { x: number; y: number };
    zoom: Zoom;
    last: number;
    acc: number;
  } | null>(null);
  const drag = useRef<{ x: number; y: number; zoom: Zoom; moved: boolean; t: number } | null>(null);
  const track = useRef({ x: 0, y: 0, t: 0, vx: 0, vy: 0 });
  const glide = useRef(0);
  const lastTap = useRef({ t: 0, x: 0, y: 0 });
  const zoomRef = useRef(zoom);
  zoomRef.current = zoom;
  const live = useRef(0);
  const [liveDeg, setLiveDeg] = useState(0);
  const [interacting, setInteracting] = useState(false);
  const sign = flipSign(flip);

  const cb = useRef({ onZoom, onRotate, sign, rotation });
  cb.current = { onZoom, onRotate, sign, rotation };

  const local = (x: number, y: number) => {
    const r = ref.current!.getBoundingClientRect();
    return { x: x - r.left - r.width / 2, y: y - r.top - r.height / 2 };
  };
  /** Zoom keeping point p fixed (p relative to the box centre), plus an optional extra pan. */
  const zoomAt = (
    from: Zoom,
    s: number,
    p: { x: number; y: number },
    pan = { x: 0, y: 0 },
    soft = false,
  ) => {
    const k = s / from.s;
    const b = boxRef.current;
    return clampZoom(
      { s, x: p.x - (p.x - from.x) * k + pan.x, y: p.y - (p.y - from.y) * k + pan.y },
      b.w,
      b.h,
      soft,
    );
  };

  const stopGlide = () => {
    cancelAnimationFrame(glide.current);
  };

  const setLive = (v: number) => {
    live.current = v;
    setLiveDeg(v);
  };

  /** On-screen angle of the image right now, including the live twist. */
  const visual = (extra = 0) => cb.current.sign * cb.current.rotation + extra;

  const commitRotation = () => {
    const v0 = visual();
    const v1 = v0 + live.current;
    const nearest = Math.round(v1 / 90) * 90;
    const target = Math.abs(v1 - nearest) <= SNAP_DEG ? nearest : v1;
    const delta = target - v0;
    setLive(0);
    if (Math.abs(delta) > 0.01) cb.current.onRotate(cb.current.sign * delta);
  };

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      stopGlide();
      if (e.shiftKey) {
        cb.current.onRotate(cb.current.sign * -(e.deltaY || e.deltaX) * 0.1);
        return;
      }
      const z = zoomRef.current;
      const s = z.s * Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.0025));
      cb.current.onZoom(zoomAt(z, s, local(e.clientX, e.clientY)));
    };
    el.addEventListener("wheel", onWheel, { passive: false });
    return () => {
      el.removeEventListener("wheel", onWheel);
      stopGlide();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const startPinch = () => {
    const [a, b] = [...pointers.current.values()];
    gesture.current = {
      dist: Math.hypot(a.x - b.x, a.y - b.y) || 1,
      mid: local((a.x + b.x) / 2, (a.y + b.y) / 2),
      zoom: zoomRef.current,
      last: Math.atan2(b.y - a.y, b.x - a.x),
      acc: 0,
    };
    setLive(0);
    drag.current = null;
  };

  const onPointerDown = (e: React.PointerEvent) => {
    stopGlide();
    ref.current?.setPointerCapture(e.pointerId);
    pointers.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    setInteracting(true);
    track.current = { x: e.clientX, y: e.clientY, t: performance.now(), vx: 0, vy: 0 };
    if (pointers.current.size === 2) startPinch();
    else if (pointers.current.size === 1)
      drag.current = {
        x: e.clientX,
        y: e.clientY,
        zoom: zoomRef.current,
        moved: false,
        t: performance.now(),
      };
  };

  const onPointerMove = (e: React.PointerEvent) => {
    if (!pointers.current.has(e.pointerId)) return;
    pointers.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    const g = gesture.current;
    if (pointers.current.size >= 2 && g) {
      const [a, b] = [...pointers.current.values()];
      const mid = local((a.x + b.x) / 2, (a.y + b.y) / 2);
      // Unwrap the finger angle so a full twist never jumps at ±180°.
      const ang = Math.atan2(b.y - a.y, b.x - a.x);
      let d = ang - g.last;
      if (d > Math.PI) d -= 2 * Math.PI;
      else if (d < -Math.PI) d += 2 * Math.PI;
      g.acc += d;
      g.last = ang;
      const dθ = g.acc;
      const cos = Math.cos(dθ);
      const sin = Math.sin(dθ);
      const s = g.zoom.s * (Math.hypot(a.x - b.x, a.y - b.y) / g.dist);
      // Rotate about the start midpoint, then zoom about it, then follow the fingers.
      const px = g.mid.x - g.zoom.x;
      const py = g.mid.y - g.zoom.y;
      const rotated: Zoom = {
        s: g.zoom.s,
        x: g.mid.x - (cos * px - sin * py),
        y: g.mid.y - (sin * px + cos * py),
      };
      onZoom(zoomAt(rotated, s, g.mid, { x: mid.x - g.mid.x, y: mid.y - g.mid.y }, true));
      setLive((dθ * 180) / Math.PI);
    } else if (drag.current) {
      const d = drag.current;
      const dx = e.clientX - d.x;
      const dy = e.clientY - d.y;
      if (Math.hypot(dx, dy) > 6) d.moved = true;
      const now = performance.now();
      const tr = track.current;
      const dt = Math.max(1, now - tr.t);
      tr.vx = 0.8 * tr.vx + 0.2 * (((e.clientX - tr.x) / dt) * 16);
      tr.vy = 0.8 * tr.vy + 0.2 * (((e.clientY - tr.y) / dt) * 16);
      tr.x = e.clientX;
      tr.y = e.clientY;
      tr.t = now;
      if (d.zoom.s > 1) {
        const b = boxRef.current;
        onZoom(clampZoom({ ...d.zoom, x: d.zoom.x + dx, y: d.zoom.y + dy }, b.w, b.h));
      }
    }
  };

  const startGlide = (vx: number, vy: number) => {
    const tick = () => {
      vx *= 0.93;
      vy *= 0.93;
      const z = zoomRef.current;
      const b = boxRef.current;
      const next = clampZoom({ ...z, x: z.x + vx, y: z.y + vy }, b.w, b.h);
      // Stop an axis as soon as it hits the edge.
      if (next.x !== z.x + vx) vx = 0;
      if (next.y !== z.y + vy) vy = 0;
      cb.current.onZoom(next);
      if (Math.hypot(vx, vy) > 0.4) glide.current = requestAnimationFrame(tick);
      else setInteracting(false);
    };
    glide.current = requestAnimationFrame(tick);
  };

  const onPointerUp = (e: React.PointerEvent) => {
    const d = drag.current;
    pointers.current.delete(e.pointerId);

    if (gesture.current && pointers.current.size < 2) {
      // Fingers lifted: settle rotation (snap) and spring back from under-zoom.
      gesture.current = null;
      commitRotation();
      const z = zoomRef.current;
      const b = boxRef.current;
      if (z.s < 1) onZoom(clampZoom(z, b.w, b.h));
    }
    if (pointers.current.size === 1) {
      // Pinch → pan continuation without a jump.
      const [p] = [...pointers.current.values()];
      drag.current = { x: p.x, y: p.y, zoom: zoomRef.current, moved: true, t: 0 };
      track.current = { x: p.x, y: p.y, t: performance.now(), vx: 0, vy: 0 };
      return;
    }
    if (pointers.current.size > 0) return;
    drag.current = null;
    if (!d) return setInteracting(false);

    const dx = e.clientX - d.x;
    if (
      d.moved &&
      d.zoom.s === 1 &&
      onSwipe &&
      Math.abs(dx) > 70 &&
      Math.abs(dx) > Math.abs(e.clientY - d.y) * 1.4
    ) {
      setInteracting(false);
      onSwipe(dx < 0 ? 1 : -1);
      return;
    }
    if (!d.moved && performance.now() - d.t < 300) {
      setInteracting(false);
      const now = performance.now();
      const lt = lastTap.current;
      if (now - lt.t < 320 && Math.hypot(e.clientX - lt.x, e.clientY - lt.y) < 30) {
        const z = zoomRef.current;
        onZoom(z.s > 1.05 ? identityZoom : zoomAt(z, 2.5, local(e.clientX, e.clientY)));
        lastTap.current = { t: 0, x: 0, y: 0 };
      } else lastTap.current = { t: now, x: e.clientX, y: e.clientY };
      return;
    }
    // Momentum only when the finger was still moving as it lifted.
    const tr = track.current;
    const fresh = performance.now() - tr.t < 80;
    if (d.moved && zoomRef.current.s > 1 && fresh && Math.hypot(tr.vx, tr.vy) > 1.2)
      startGlide(tr.vx, tr.vy);
    else setInteracting(false);
  };

  const angle = visual(liveDeg);
  const near = Math.abs(angle - Math.round(angle / 90) * 90) <= SNAP_DEG;
  const showAngle = interacting && gesture.current !== null && Math.abs(liveDeg) > 0.5;

  return (
    <div
      ref={ref}
      onPointerDown={onPointerDown}
      onPointerMove={onPointerMove}
      onPointerUp={onPointerUp}
      onPointerCancel={onPointerUp}
      className={`absolute inset-0 touch-none overflow-hidden select-none ${zoom.s > 1 ? "cursor-grab active:cursor-grabbing" : "cursor-zoom-in"}`}
    >
      <div
        className={`absolute inset-0 ${interacting ? "" : "transition-transform duration-200 ease-out"}`}
        style={{ transform: `translate(${zoom.x}px, ${zoom.y}px) scale(${zoom.s})` }}
      >
        <OrientedImage
          src={src}
          rotation={rotation + sign * liveDeg}
          flip={flip}
          alt={alt}
          className="absolute inset-2"
          animate={!interacting}
        />
      </div>

      {showAngle && (
        <>
          {/* Alignment grid helps line handwriting up with the screen edges. */}
          <div
            aria-hidden="true"
            className="pointer-events-none absolute inset-0 opacity-40"
            style={{
              backgroundImage:
                "linear-gradient(to right, rgb(255 255 255 / 0.35) 1px, transparent 1px), linear-gradient(to bottom, rgb(255 255 255 / 0.35) 1px, transparent 1px)",
              backgroundSize: "12.5% 12.5%",
            }}
          />
          <div
            className={`pointer-events-none absolute top-16 left-1/2 -translate-x-1/2 rounded-full px-3.5 py-1.5 text-sm font-semibold tabular-nums shadow-pop backdrop-blur ${
              near ? "bg-accent text-white" : "bg-[#0a1222]/80 text-white"
            }`}
          >
            {Math.round(normalizeDeg(angle))}°
          </div>
        </>
      )}
    </div>
  );
}
