// 界面和主进程之间的唯一出入口：读状态用 useBoardView，做事用 run（失败时弹提示）。
import { useSyncExternalStore } from 'react';
import type { BoardView } from '../../shared/board-view';
import type { BoardCommand, CommandResult } from '../../shared/commands';

export const board = window.board;

let current: BoardView | null = null;
const listeners = new Set<() => void>();

function publish(view: BoardView): void {
  current = view;
  for (const listener of listeners) listener();
}

board.onView(publish);
board.getView().then(publish, (error: unknown) => console.error(error));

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

/** 发命令；失败时弹提示，返回是否成功。 */
export async function run(command: BoardCommand): Promise<boolean> {
  let result: CommandResult;
  try {
    result = await board.command(command);
  } catch (error) {
    toast(String(error));
    return false;
  }
  if (!result.ok) toast(result.error);
  return result.ok;
}
