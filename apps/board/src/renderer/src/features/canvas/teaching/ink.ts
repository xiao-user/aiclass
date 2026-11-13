// 学生草稿纸的矢量笔迹 → SVG（看作答时直接显示；放到画布上时当图片，老师在上面批注）。
// 笔画的点是 [x, y, 压力, x, y, 压力, …]，单位同学生端画布。

export interface InkStroke {
  readonly id: string;
  readonly color: number;
  readonly width: number;
  readonly points: readonly number[];
}

export function strokePath(points: readonly number[]): string {
  let d = '';
  for (let i = 0; i + 1 < points.length; i += 3) {
    d += `${i === 0 ? 'M' : 'L'}${points[i]!.toFixed(1)} ${points[i + 1]!.toFixed(1)}`;
  }
  return d;
}

export function strokeColor(color: number): string {
  return `#${(color & 0xffffff).toString(16).padStart(6, '0')}`;
}

/** 笔迹的外框（留 10 的边），没有笔画时给一块 100 × 100 的空白。 */
export function inkBounds(strokes: readonly InkStroke[]): {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
} {
  const xs = strokes.flatMap((stroke) => stroke.points.filter((_, i) => i % 3 === 0));
  const ys = strokes.flatMap((stroke) => stroke.points.filter((_, i) => i % 3 === 1));
  const minX = Math.min(0, ...xs);
  const minY = Math.min(0, ...ys);
  return {
    x: minX - 10,
    y: minY - 10,
    width: Math.max(100, ...xs) - minX + 20,
    height: Math.max(100, ...ys) - minY + 20,
  };
}

/** 一张独立的 SVG（米色纸底），可以当图片用。 */
export function inkToSvg(strokes: readonly InkStroke[]): { svg: string; width: number; height: number } {
  const box = inkBounds(strokes);
  const paths = strokes
    .map(
      (stroke) =>
        `<path d="${strokePath(stroke.points)}" fill="none" stroke="${strokeColor(stroke.color)}" ` +
        `stroke-width="${stroke.width}" stroke-linecap="round" stroke-linejoin="round"/>`,
    )
    .join('');
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="${Math.ceil(box.width)}" height="${Math.ceil(box.height)}" ` +
    `viewBox="${box.x} ${box.y} ${box.width} ${box.height}">` +
    `<rect x="${box.x}" y="${box.y}" width="${box.width}" height="${box.height}" fill="#fffdf6"/>${paths}</svg>`;
  return { svg, width: Math.ceil(box.width), height: Math.ceil(box.height) };
}
