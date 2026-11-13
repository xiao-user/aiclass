// 预加载脚本（沙箱里运行，只能用 electron 的少数模块）。只把列好的调用挂到 window.board，
// 不把 ipcRenderer 本身交给页面（安全清单第 3 条）；推送事件包一层，页面拿不到 event 对象。
import { contextBridge, ipcRenderer, type IpcRendererEvent } from 'electron';
import type { BoardView, LessonReport, StudentWorkFrame } from '../shared/board-view';
import type { BoardCommand, CommandResult } from '../shared/commands';
import {
  IPC,
  IPC_EVENTS,
  type BankAnswer,
  type BoardApi,
  type BoardInfo,
  type CaptureResult,
} from '../shared/ipc-contract';

function subscribe<T>(channel: string, listener: (value: T) => void): () => void {
  const wrapped = (_event: IpcRendererEvent, value: T) => listener(value);
  ipcRenderer.on(channel, wrapped);
  return () => ipcRenderer.removeListener(channel, wrapped);
}

const api: BoardApi = {
  getInfo: () => ipcRenderer.invoke(IPC.getInfo) as Promise<BoardInfo>,
  getView: () => ipcRenderer.invoke(IPC.getView) as Promise<BoardView>,
  command: (command: BoardCommand) => ipcRenderer.invoke(IPC.command, command) as Promise<CommandResult>,
  captureScreen: () => ipcRenderer.invoke(IPC.capture) as Promise<CaptureResult | null>,
  report: () => ipcRenderer.invoke(IPC.report) as Promise<LessonReport | null>,
  setScene: (png, width, height, follow) =>
    ipcRenderer.invoke(IPC.setScene, png, width, height, follow) as Promise<CommandResult>,
  bank: (query) => ipcRenderer.invoke(IPC.bank, query) as Promise<BankAnswer>,
  onView: (listener) => subscribe<BoardView>(IPC_EVENTS.view, listener),
  onStudentWork: (listener) => subscribe<StudentWorkFrame>(IPC_EVENTS.studentWork, listener),
};

contextBridge.exposeInMainWorld('board', api);
