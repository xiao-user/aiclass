import { useSyncExternalStore } from 'react';
import type { BoardView } from '../../shared/board-view';
import type { BoardCommand, CommandResult } from '../../shared/commands';
import type { CaptureContext, CaptureResult } from '../../shared/ipc-contract';

export const board = window.board;

let current: BoardView | null = null;
const listeners = new Set<() => void>();

function publish(view: BoardView): void {
  const mm = view.window?.mm;
  if (mm !== undefined && mm !== current?.window?.mm) document.documentElement.style.setProperty('--mm', `${mm}px`);
  current = view;
  for (const listener of listeners) listener();
}

export function startBoardView(): void {
  board.onView(publish);
  board.getView().then(publish, (error: unknown) => console.error(error));
}

export function useBoardView(): BoardView | null {
  return useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => current,
  );
}

type ToastListener = (message: string) => void;
const toastListeners = new Set<ToastListener>();

export function onToast(listener: ToastListener): () => void {
  toastListeners.add(listener);
  return () => toastListeners.delete(listener);
}

export function toast(message: string): void {
  for (const listener of toastListeners) listener(message);
}

export async function captureScreen(
  quick = true,
  batch = false,
  context?: CaptureContext,
): Promise<CaptureResult | null> {
  try {
    const result = await board.captureScreen(quick, batch, context);
    if (result.ok) return result.image;
    toast(result.error);
  } catch (error) {
    console.error('[screen capture]', error);
    toast('无法开始截图，请重试');
  }
  return null;
}

export async function run(command: BoardCommand): Promise<boolean> {
  let result: CommandResult;
  try {
    result = await board.command(command);
  } catch (error) {
    console.error('[board command]', command.c, error);
    toast('操作未完成，请重试');
    return false;
  }
  if (!result.ok) toast(result.error);
  return result.ok;
}
