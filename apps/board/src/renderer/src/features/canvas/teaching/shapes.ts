// 教学用的图形：坐标系、数轴、田字格、函数图。只算几何，返回普通对象；
// 换成 Excalidraw 的元素只在 ExcalidrawHost 里做一次（不依赖它的内部类型，升级时只改那一处）。
// 单位：画布坐标（Excalidraw 的场景像素，y 向下）。

export type Point = readonly [number, number];

export type Shape =
  | {
      readonly type: 'line' | 'arrow';
      readonly x: number;
      readonly y: number;
      /** 相对 (x, y) 的点。 */
      readonly points: readonly Point[];
      readonly dashed?: boolean;
      readonly strokeWidth?: number;
      readonly color?: string;
    }
  | {
      readonly type: 'text';
      readonly x: number;
      readonly y: number;
      readonly text: string;
      readonly fontSize: number;
      readonly color?: string;
    }
  | {
      readonly type: 'rectangle';
      readonly x: number;
      readonly y: number;
      readonly width: number;
      readonly height: number;
      readonly color?: string;
    };

/** 坐标系的范围和比例：unit = 数学上的 1 在画布上多长。 */
export interface Axes {
  readonly center: Point;
  readonly unit: number;
  readonly xMin: number;
  readonly xMax: number;
  readonly yMin: number;
  readonly yMax: number;
}

const TICK = 6;
const LABEL = 18;
const PAD = 0.6;
const AXIS_COLOR = '#1e1e1e';

/** 数学坐标 → 画布坐标。 */
export function toCanvas(axes: Axes, x: number, y: number): Point {
  return [axes.center[0] + x * axes.unit, axes.center[1] - y * axes.unit];
}

function integersBetween(min: number, max: number): number[] {
  const out: number[] = [];
  for (let n = Math.ceil(min); n <= Math.floor(max); n += 1) if (n !== 0) out.push(n);
  return out;
}

/** 刻度标签太密时隔几个标一个（相邻标签至少隔 28 个画布像素）。 */
function labelStep(unit: number): number {
  return Math.max(1, Math.ceil(28 / unit));
}

/** 平面直角坐标系：两条带箭头的轴、整数刻度、刻度数字、x / y / O。 */
export function axesShapes(axes: Axes): Shape[] {
  const [cx, cy] = axes.center;
  const { unit } = axes;
  const left = (axes.xMin - PAD) * unit;
  const right = (axes.xMax + PAD) * unit;
  const top = -(axes.yMax + PAD) * unit;
  const bottom = -(axes.yMin - PAD) * unit;
  const step = labelStep(unit);
  const shapes: Shape[] = [
    {
      type: 'arrow',
      x: cx + left,
      y: cy,
      points: [
        [0, 0],
        [right - left, 0],
      ],
      color: AXIS_COLOR,
    },
    {
      type: 'arrow',
      x: cx,
      y: cy + bottom,
      points: [
        [0, 0],
        [0, top - bottom],
      ],
      color: AXIS_COLOR,
    },
    { type: 'text', x: cx + right + 6, y: cy - LABEL, text: 'x', fontSize: LABEL, color: AXIS_COLOR },
    { type: 'text', x: cx + 8, y: cy + top - LABEL, text: 'y', fontSize: LABEL, color: AXIS_COLOR },
    { type: 'text', x: cx - LABEL, y: cy + 4, text: 'O', fontSize: LABEL, color: AXIS_COLOR },
  ];
  for (const n of integersBetween(axes.xMin, axes.xMax)) {
    const x = cx + n * unit;
    shapes.push({
      type: 'line',
      x,
      y: cy - TICK / 2,
      points: [
        [0, 0],
        [0, TICK],
      ],
      color: AXIS_COLOR,
      strokeWidth: 1,
    });
    if (n % step === 0) shapes.push({ type: 'text', x: x - 6, y: cy + 6, text: String(n), fontSize: LABEL - 4 });
  }
  for (const n of integersBetween(axes.yMin, axes.yMax)) {
    const y = cy - n * unit;
    shapes.push({
      type: 'line',
      x: cx - TICK / 2,
      y,
      points: [
        [0, 0],
        [TICK, 0],
      ],
      color: AXIS_COLOR,
      strokeWidth: 1,
    });
    if (n % step === 0)
      shapes.push({ type: 'text', x: cx - LABEL - 8, y: y - 8, text: String(n), fontSize: LABEL - 4 });
  }
  return shapes;
}

/** 数轴：一条带箭头的线，原点、整数刻度和数字。 */
export function numberLineShapes(center: Point, unit: number, min: number, max: number): Shape[] {
  const [cx, cy] = center;
  const left = (min - PAD) * unit;
  const right = (max + PAD) * unit;
  const step = labelStep(unit);
  const shapes: Shape[] = [
    {
      type: 'arrow',
      x: cx + left,
      y: cy,
      points: [
        [0, 0],
        [right - left, 0],
      ],
      color: AXIS_COLOR,
    },
    {
      type: 'line',
      x: cx,
      y: cy - TICK,
      points: [
        [0, 0],
        [0, TICK * 2],
      ],
      color: AXIS_COLOR,
      strokeWidth: 1,
    },
    { type: 'text', x: cx - 5, y: cy + 8, text: '0', fontSize: LABEL - 2 },
  ];
  for (const n of integersBetween(min, max)) {
    const x = cx + n * unit;
    shapes.push({
      type: 'line',
      x,
      y: cy - TICK,
      points: [
        [0, 0],
        [0, TICK * 2],
      ],
      color: AXIS_COLOR,
      strokeWidth: 1,
    });
    if (n % step === 0) shapes.push({ type: 'text', x: x - 6, y: cy + 8, text: String(n), fontSize: LABEL - 2 });
  }
  return shapes;
}

/** 田字格：一行行方格，每格中间一横一竖的虚线（练字、写数字）。 */
export function tianzigeShapes(origin: Point, cell: number, cols: number, rows: number): Shape[] {
  const shapes: Shape[] = [];
  const color = '#c2410c';
  for (let row = 0; row < rows; row += 1) {
    for (let col = 0; col < cols; col += 1) {
      const x = origin[0] + col * cell;
      const y = origin[1] + row * cell;
      shapes.push(
        { type: 'rectangle', x, y, width: cell, height: cell, color },
        {
          type: 'line',
          x,
          y: y + cell / 2,
          points: [
            [0, 0],
            [cell, 0],
          ],
          dashed: true,
          color,
          strokeWidth: 1,
        },
        {
          type: 'line',
          x: x + cell / 2,
          y,
          points: [
            [0, 0],
            [0, cell],
          ],
          dashed: true,
          color,
          strokeWidth: 1,
        },
      );
    }
  }
  return shapes;
}

/**
 * 函数图：在坐标系的 x 范围里取点，算出的值超出 y 范围、不是有限数、或者相邻两点跳得太大（渐近线）时断开，
 * 每一段连续的曲线是一条折线。
 */
export function plotShapes(f: (x: number) => number, axes: Axes, color = '#1971c2'): Shape[] {
  const steps = Math.min(2000, Math.max(100, Math.round(((axes.xMax - axes.xMin) * axes.unit) / 2)));
  const span = axes.yMax - axes.yMin;
  const segments: Point[][] = [];
  let current: Point[] = [];
  let previous: number | undefined;
  for (let i = 0; i <= steps; i += 1) {
    const x = axes.xMin + ((axes.xMax - axes.xMin) * i) / steps;
    const y = f(x);
    const inside = Number.isFinite(y) && y >= axes.yMin - span * 0.05 && y <= axes.yMax + span * 0.05;
    const jump = previous !== undefined && inside && Math.abs(y - previous) > span;
    if (!inside || jump) {
      if (current.length > 1) segments.push(current);
      current = [];
    }
    if (inside) current.push(toCanvas(axes, x, Math.min(axes.yMax, Math.max(axes.yMin, y))));
    previous = inside ? y : undefined;
  }
  if (current.length > 1) segments.push(current);
  return segments.map((segment) => {
    const [x0, y0] = segment[0]!;
    return {
      type: 'line' as const,
      x: x0,
      y: y0,
      points: segment.map(([x, y]): Point => [x - x0, y - y0]),
      color,
      strokeWidth: 2,
    };
  });
}

export interface Box {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}

/** 文字的大致外框：一个字按 1 个字号宽（数字、字母按 0.6 个），一行按 1.25 个字号高。只用来排位置，不求精确。 */
function textBox(text: string, fontSize: number): { width: number; height: number } {
  const lines = text.split('\n');
  const widest = Math.max(
    ...lines.map((line) => [...line].reduce((sum, char) => sum + (char.charCodeAt(0) > 0xff ? 1 : 0.6), 0)),
  );
  return { width: widest * fontSize, height: lines.length * fontSize * 1.25 };
}

/** 一组图形的外框；没有图形时返回 null。 */
export function boundsOf(shapes: readonly Shape[]): Box | null {
  let minX = Infinity;
  let minY = Infinity;
  let maxX = -Infinity;
  let maxY = -Infinity;
  const include = (x: number, y: number) => {
    minX = Math.min(minX, x);
    minY = Math.min(minY, y);
    maxX = Math.max(maxX, x);
    maxY = Math.max(maxY, y);
  };
  for (const shape of shapes) {
    switch (shape.type) {
      case 'line':
      case 'arrow':
        for (const [dx, dy] of shape.points) include(shape.x + dx, shape.y + dy);
        break;
      case 'text': {
        const size = textBox(shape.text, shape.fontSize);
        include(shape.x, shape.y);
        include(shape.x + size.width, shape.y + size.height);
        break;
      }
      case 'rectangle':
        include(shape.x, shape.y);
        include(shape.x + shape.width, shape.y + shape.height);
        break;
    }
  }
  return minX === Infinity ? null : { x: minX, y: minY, width: maxX - minX, height: maxY - minY };
}

export function translate(shapes: readonly Shape[], dx: number, dy: number): Shape[] {
  return shapes.map((shape) => ({ ...shape, x: shape.x + dx, y: shape.y + dy }));
}
