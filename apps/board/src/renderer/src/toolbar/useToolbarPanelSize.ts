import { useLayoutEffect } from 'react';
import type { BoardView } from '../../../shared/board-view';
import { board } from '../api';

export function useToolbarPanelSize(body: HTMLDivElement | null, view: BoardView | null): void {
  const open = view?.window?.toolbar.panelOpen ?? false;
  const panel = view?.window?.toolbar.panel ?? 'more';
  const displays = view?.window?.displays.length ?? 0;
  const live = view?.lesson !== null && view?.lesson !== undefined && !view.lesson.ended;
  const projecting = view?.lesson?.projecting ?? false;
  const updateStatus = view?.update?.status ?? 'idle';
  useLayoutEffect(() => {
    const dialog = body?.parentElement;
    if (!body || !dialog || !open) return;
    let previous = '';
    let frame = 0;
    const measure = () => {
      const height = Math.ceil(dialog.getBoundingClientRect().height + body.scrollHeight - body.clientHeight);
      const width = innerWidth;
      const key = `${width}:${height}`;
      if (height <= 0 || previous === key) return;
      previous = key;
      void board.command({ c: 'window.panel.size', panel, width, height }).catch(console.error);
    };
    const observer = new ResizeObserver(() => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(measure);
    });
    for (const element of [dialog, ...dialog.children, ...body.children]) observer.observe(element);
    measure();
    return () => {
      observer.disconnect();
      cancelAnimationFrame(frame);
    };
  }, [body, open, panel, displays, live, projecting, updateStatus]);
}
