import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { compileExpression } from '../src/shared/expression';
import { inkToSvg } from '../src/renderer/src/features/canvas/teaching/ink';
import { stripRemoteSources } from '../src/renderer/src/features/canvas/font-sources';
import {
  axesShapes,
  boundsOf,
  numberLineShapes,
  plotShapes,
  tianzigeShapes,
  toCanvas,
  translate,
  type Axes,
  type Shape,
} from '../src/renderer/src/features/canvas/teaching/shapes';
import { Throttle } from '../src/renderer/src/features/canvas/throttle';

const axes: Axes = { center: [500, 400], unit: 40, xMin: -5, xMax: 5, yMin: -3, yMax: 3 };
const texts = (shapes: readonly Shape[]) => shapes.flatMap((shape) => (shape.type === 'text' ? [shape.text] : []));

describe('坐标系和数轴', () => {
  it('数学坐标换到画布：y 向上为正', () => {
    expect(toCanvas(axes, 0, 0)).toEqual([500, 400]);
    expect(toCanvas(axes, 2, 1)).toEqual([580, 360]);
  });

  it('两条带箭头的轴、每个整数一道刻度，标了 x / y / O', () => {
    const shapes = axesShapes(axes);
    expect(shapes.filter((shape) => shape.type === 'arrow')).toHaveLength(2);
    expect(shapes.filter((shape) => shape.type === 'line')).toHaveLength(10 + 6);
    expect(texts(shapes)).toEqual(expect.arrayContaining(['x', 'y', 'O', '-5', '5', '3', '-3']));
  });

  it('刻度太密时隔几个才标数字', () => {
    const dense = axesShapes({ ...axes, unit: 10, xMin: -10, xMax: 10 });
    expect(texts(dense)).toContain('3');
    expect(texts(dense)).not.toContain('1');
  });

  it('数轴有原点 0 和两边的整数', () => {
    expect(texts(numberLineShapes([0, 0], 60, -3, 3))).toEqual(['0', '-3', '-2', '-1', '1', '2', '3']);
  });

  it('田字格：每格一个方框、两条虚线', () => {
    const shapes = tianzigeShapes([0, 0], 100, 3, 2);
    expect(shapes.filter((shape) => shape.type === 'rectangle')).toHaveLength(6);
    expect(shapes.filter((shape) => shape.type === 'line' && shape.dashed === true)).toHaveLength(12);
  });
});

describe('函数图', () => {
  const f = (text: string) => {
    const compiled = compileExpression(text, ['x'])!;
    return (x: number) => compiled({ x });
  };

  it('直线是一整段，点落在 y = 2x + 1 上', () => {
    const [line, ...rest] = plotShapes(f('2x+1'), axes);
    expect(rest).toHaveLength(0);
    expect(line?.type).toBe('line');
    if (line?.type !== 'line') return;
    for (const [dx, dy] of line.points) {
      const x = (line.x + dx - 500) / 40;
      const y = -(line.y + dy - 400) / 40;
      if (y > -3 && y < 3) expect(y).toBeCloseTo(2 * x + 1, 6);
    }
  });

  it('1/x 在 x = 0 断开成两段，不画一条竖线', () => {
    expect(plotShapes(f('1/x'), axes)).toHaveLength(2);
  });

  it('定义域外不画：sqrt(x) 只有 x ≥ 0 的一段', () => {
    const segments = plotShapes(f('sqrt(x)'), axes);
    expect(segments).toHaveLength(1);
    expect(segments[0]!.x).toBeGreaterThanOrEqual(500 - 1);
  });

  it('整条都在范围外：什么都不画', () => {
    expect(plotShapes(f('x^2 + 100'), axes)).toHaveLength(0);
  });
});

describe('学生笔迹放到画布', () => {
  it('变成一张独立的 SVG，颜色和线宽照原样', () => {
    const { svg, width, height } = inkToSvg([
      { id: 's1', color: 0xff1971c2, width: 3, points: [10, 10, 0.5, 200, 120, 0.5] },
    ]);
    expect(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg"')).toBe(true);
    expect(svg).toContain('stroke="#1971c2"');
    expect(svg).toContain('d="M10.0 10.0L200.0 120.0"');
    expect(width).toBe(220);
    expect(height).toBe(140);
  });
});

describe('公式', () => {
  it('LaTeX 变成带像素尺寸的 SVG；写错的返回 null', async () => {
    const { renderFormula } = await import('../src/renderer/src/features/canvas/teaching/formula');
    const image = renderFormula('\\frac{a}{b} + x^2')!;
    expect(image.svg).toMatch(/^<svg xmlns="http:\/\/www\.w3\.org\/2000\/svg"/);
    expect(image.svg).toMatch(new RegExp(`width="${image.width}"`));
    expect(image.width).toBeGreaterThan(0);
    expect(renderFormula('\\frac{a}{')).toBeNull();
    expect(renderFormula('   ')).toBeNull();
  });
});

describe('投屏节奏', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('第一笔马上推；一秒内再画只补推一次，最后一笔一定推出去', async () => {
    const pushes: number[] = [];
    const throttle = new Throttle(() => {
      pushes.push(Date.now());
      return Promise.resolve();
    }, 1000);
    throttle.schedule();
    await vi.advanceTimersByTimeAsync(0);
    expect(pushes).toHaveLength(1);
    throttle.schedule();
    throttle.schedule();
    throttle.schedule();
    await vi.advanceTimersByTimeAsync(999);
    expect(pushes).toHaveLength(1);
    await vi.advanceTimersByTimeAsync(1);
    expect(pushes).toHaveLength(2);
    await vi.advanceTimersByTimeAsync(5000);
    expect(pushes).toHaveLength(2);
    throttle.dispose();
  });

  it('推的时候又画了：推完再补一张；推失败不影响下一次', async () => {
    let release: () => void = () => undefined;
    let calls = 0;
    const throttle = new Throttle(
      () =>
        new Promise<void>((resolve, reject) => {
          calls += 1;
          if (calls === 1) release = resolve;
          else reject(new Error('offline'));
        }),
      1000,
    );
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    throttle.schedule();
    await vi.advanceTimersByTimeAsync(0);
    throttle.schedule();
    release();
    await vi.advanceTimersByTimeAsync(1000);
    expect(calls).toBe(2);
    throttle.schedule();
    await vi.advanceTimersByTimeAsync(1000);
    expect(calls).toBe(3);
    throttle.dispose();
  });
});

describe('字体来源只留本地', () => {
  const local = 'url(app://board/excalidraw-assets/fonts/X.woff2) format("woff2")';
  const remote = 'url(https://esm.sh/@excalidraw/excalidraw@0.18.1/dist/prod/fonts/X.woff2) format("woff2")';

  it('去掉 CDN 备用地址', () => {
    expect(stripRemoteSources(`${local}, ${remote}`)).toBe(local);
  });

  it('全是网上地址、或者只有本地：原样不动', () => {
    expect(stripRemoteSources(remote)).toBe(remote);
    expect(stripRemoteSources(local)).toBe(local);
  });
});

describe('排位置用的外框', () => {
  it('坐标系的外框包住两条轴和标签；整体平移后外框跟着走', () => {
    const box = boundsOf(axesShapes(axes))!;
    expect(box.x).toBeLessThanOrEqual(500 - 5 * 40);
    expect(box.x + box.width).toBeGreaterThanOrEqual(500 + 5 * 40);
    const moved = boundsOf(translate(axesShapes(axes), 100, -50))!;
    expect(moved.x).toBeCloseTo(box.x + 100);
    expect(moved.y).toBeCloseTo(box.y - 50);
    expect(moved.width).toBeCloseTo(box.width);
  });

  it('中文按一个字号宽、字母数字按六成；多行按行数算高', () => {
    expect(boundsOf([{ type: 'text', x: 0, y: 0, text: '一次函数', fontSize: 20 }])).toEqual({
      x: 0,
      y: 0,
      width: 80,
      height: 25,
    });
    expect(boundsOf([{ type: 'text', x: 0, y: 0, text: 'ab\ncd', fontSize: 10 }])?.height).toBe(25);
    expect(boundsOf([])).toBeNull();
  });
});

describe('开发服务器的本地字体', () => {
  it('保留本机开发来源，去掉 CDN 备用来源', () => {
    const local = 'url(http://localhost:5173/excalidraw-assets/fonts/font.woff2)';
    const remote = 'url(https://esm.sh/font.woff2)';
    expect(stripRemoteSources(`${local}, ${remote}`, 'http://localhost:5173')).toBe(local);
    expect(stripRemoteSources(`${local}, ${remote}`, 'http://localhost:5174')).toBe(`${local}, ${remote}`);
  });
});
