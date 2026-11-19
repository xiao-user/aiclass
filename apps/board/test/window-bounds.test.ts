import { describe, expect, it } from 'vitest';
import fc from 'fast-check';
import {
  fitBounds,
  captureEditorBounds,
  toolbarBounds,
  toolbarPopupBounds,
  toolbarPresentationBounds,
  windowedBounds,
} from '../src/main/board/window-bounds';

describe('多窗口边界', () => {
  it('原生答案窗对四角/大选区就近定位，长内容约束到来源工作区', () => {
    for (const mm of [1, 2])
      for (const work of [
        { x: -1920, y: 24, width: 1920, height: 1056 },
        { x: 0, y: 0, width: 900, height: 480 },
      ]) {
        for (const region of [
          { x: 0, y: 0, width: 99, height: 99 },
          { x: 70, y: 70, width: 25, height: 25 },
          { x: 5, y: 5, width: 10, height: 20 },
        ]) {
          const bounds = captureEditorBounds(work, work, region, mm, 2000);
          expect(bounds.x).toBeGreaterThanOrEqual(work.x + 16 * mm);
          expect(bounds.y).toBeGreaterThanOrEqual(work.y + 16 * mm);
          expect(bounds.x + bounds.width).toBeLessThanOrEqual(work.x + work.width - 16 * mm);
          expect(bounds.y + bounds.height).toBeLessThanOrEqual(work.y + work.height - 16 * mm);
        }
      }
  });
  it('原生工具条边界就是内容尺寸，阴影不增加展开/折叠区域', () => {
    const work = { x: -3840, y: 0, width: 3840, height: 2160 };
    for (const mm of [1, 1.5, 2]) {
      const base = toolbarBounds(work, mm);
      const folded = toolbarPresentationBounds(work, mm, base, 'folded');
      expect(base.width).toBe(1040 * mm);
      expect(base.height).toBe(80 * mm);
      expect(folded.width).toBe(200 * mm);
      expect(folded.height).toBe(64 * mm);
      expect(base.y + base.height).toBe(work.y + work.height - 16);
      expect(folded.y + folded.height).toBe(base.y + base.height);
    }
  });
  it('跟随弹窗优先上方，工具条靠近顶边时翻到下方', () => {
    const work = { x: -1920, y: 24, width: 1920, height: 1056 };
    for (const y of [24, 900]) {
      const anchor = { x: -1600, y, width: 1040, height: 80 };
      const popup = toolbarPopupBounds(work, anchor, 1, undefined, 200);
      expect(popup.x).toBeGreaterThanOrEqual(work.x);
      expect(popup.x + popup.width).toBeLessThanOrEqual(work.x + work.width);
      if (y === 24) expect(popup.y).toBe(anchor.y + anchor.height + 4);
      else expect(popup.y + popup.height).toBe(anchor.y - 4);
    }
  });
  it('竖向控制条默认靠右，折叠保留底边，弹窗向屏幕内侧打开', () => {
    const work = { x: -1920, y: 24, width: 1920, height: 1056 };
    const bar = toolbarBounds(work, 1, undefined, 'vertical');
    const folded = toolbarPresentationBounds(work, 1, bar, 'folded', 'vertical');
    expect(bar.x + bar.width).toBe(work.x + work.width - 16);
    expect(bar.height).toBeGreaterThan(bar.width);
    expect(folded.height).toBeLessThan(bar.height);
    expect(folded.width).toBe(bar.width);
    expect(folded.y + folded.height).toBe(bar.y + bar.height);
    for (const x of [work.x, bar.x]) {
      const popup = toolbarPopupBounds(work, { ...bar, x }, 1, 0.5, 300, 'vertical');
      expect(popup.y + popup.height / 2).toBe(bar.y + bar.height / 2);
      if (x === work.x) expect(popup.x).toBe(x + bar.width + 4);
      else expect(popup.x + popup.width).toBe(x - 4);
    }
  });
  it('窄屏、负坐标和高缩放下弹窗保持在工作区内', () => {
    fc.assert(
      fc.property(
        fc.integer({ min: 240, max: 4000 }),
        fc.integer({ min: 200, max: 2400 }),
        fc.double({ min: 0.5, max: 3, noNaN: true }),
        fc.integer({ min: 80, max: 3000 }),
        (width, height, mm, contentHeight) => {
          const work = { x: -width, y: 24, width, height };
          const popup = toolbarPopupBounds(work, toolbarBounds(work, mm), mm, undefined, contentHeight);
          expect(popup.x).toBeGreaterThanOrEqual(work.x);
          expect(popup.y).toBeGreaterThanOrEqual(work.y);
          expect(popup.x + popup.width).toBeLessThanOrEqual(work.x + width);
          expect(popup.y + popup.height).toBeLessThanOrEqual(work.y + height);
        },
      ),
    );
  });
  it('实际内容决定高度，与原生工具条只留一份spacing的距离', () => {
    const work = { x: 0, y: 0, width: 1920, height: 1080 };
    const bar = toolbarBounds(work, 1);
    const more = toolbarPopupBounds(work, bar, 1, 0.8, 300);
    const confirm = toolbarPopupBounds(work, bar, 1, 0.8, 140);
    expect(more.height).toBe(300);
    expect(confirm.height).toBe(140);
    expect(more.y + more.height).toBe(bar.y - 4);
    expect(confirm.y + confirm.height).toBe(more.y + more.height);
  });

  it('副屏拔掉后，不论原来的坐标和尺寸如何，窗口回到可见区域', () => {
    fc.assert(
      fc.property(
        fc.record({
          x: fc.integer({ min: -8000, max: 8000 }),
          y: fc.integer({ min: -8000, max: 8000 }),
          width: fc.integer({ min: 1, max: 8000 }),
          height: fc.integer({ min: 1, max: 8000 }),
        }),
        (bounds) => {
          const work = { x: -1920, y: 24, width: 1920, height: 1056 };
          const fitted = fitBounds(bounds, work);
          expect(fitted.x).toBeGreaterThanOrEqual(work.x);
          expect(fitted.y).toBeGreaterThanOrEqual(work.y);
          expect(fitted.x + fitted.width).toBeLessThanOrEqual(work.x + work.width);
          expect(fitted.y + fitted.height).toBeLessThanOrEqual(work.y + work.height);
        },
      ),
    );
  });
  it('负坐标副屏上的工具条仍在屏幕底部，窄工作区也放得下', () => {
    for (const work of [
      { x: -3840, y: 0, width: 3840, height: 2160 },
      { x: 0, y: 20, width: 480, height: 600 },
    ]) {
      const bounds = toolbarBounds(work, 2);
      expect(bounds.x).toBeGreaterThanOrEqual(work.x);
      expect(bounds.x + bounds.width).toBeLessThanOrEqual(work.x + work.width);
      expect(bounds.y + bounds.height).toBeLessThanOrEqual(work.y + work.height);
      expect(bounds.y + bounds.height).toBeGreaterThan(work.y + work.height / 2);
    }
  });
  it('窗口模式留出周围空间，切回时保留已有尺寸', () => {
    const work = { x: 1920, y: 0, width: 1920, height: 1080 };
    const bounds = windowedBounds(work, { x: 0, y: 0, width: 960, height: 640 });
    expect(bounds.width).toBe(960);
    expect(bounds.height).toBe(640);
    expect(bounds.x).toBeGreaterThan(work.x);
    expect(bounds.x + bounds.width).toBeLessThan(work.x + work.width);
  });
});

it('更多弹窗跟随移动后的按钮中心且仍被屏幕约束', () => {
  const work = { x: 0, y: 0, width: 1920, height: 1080 };
  const bar = { x: 440, y: 980, width: 1040, height: 80 };
  const left = toolbarPopupBounds(work, bar, 1, 0.15);
  const right = toolbarPopupBounds(work, bar, 1, 0.85);
  expect(right.x).toBeGreaterThan(left.x);
  expect(left.x + left.width / 2).toBeCloseTo(bar.x + bar.width * 0.15);
  expect(right.x + right.width).toBeLessThanOrEqual(work.width);
});
