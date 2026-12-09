import { contextBridge, ipcRenderer, type IpcRendererEvent } from 'electron';
import type { ArchiveIndex, ArchivedLesson } from '../shared/exercise-archive';
import type { CanvasDelivery } from '../shared/canvas-inbox';
import type { BoardView, LessonReport, StudentWorkFrame } from '../shared/board-view';
import type { BoardCommand, CommandResult } from '../shared/commands';
import {
  IPC,
  IPC_EVENTS,
  type BankAnswer,
  type BoardApi,
  type BoardInfo,
  type CaptureAnswer,
  type CaptureResult,
} from '../shared/ipc-contract';

function subscribe<T>(channel: string, listener: (value: T) => void): () => void {
  const wrapped = (_event: IpcRendererEvent, value: T) => listener(value);
  ipcRenderer.on(channel, wrapped);
  return () => ipcRenderer.removeListener(channel, wrapped);
}

const api: BoardApi = {
  connectCloud: (classroomToken, gatewayToken) =>
    ipcRenderer.invoke(IPC.connectCloud, classroomToken, gatewayToken) as Promise<CommandResult>,
  canvasSend: (scope, image) => ipcRenderer.invoke(IPC.canvasSend, scope, image) as Promise<CommandResult>,
  canvasInbox: (scope) => ipcRenderer.invoke(IPC.canvasInbox, scope) as Promise<readonly CanvasDelivery[]>,
  canvasAck: (scope, ids) => ipcRenderer.invoke(IPC.canvasAck, scope, ids) as Promise<void>,
  onCanvasInbox: (listener) => subscribe<string>(IPC_EVENTS.canvasInbox, listener),
  getInfo: () => ipcRenderer.invoke(IPC.getInfo) as Promise<BoardInfo>,
  getView: () => ipcRenderer.invoke(IPC.getView) as Promise<BoardView>,
  command: (command: BoardCommand) => ipcRenderer.invoke(IPC.command, command) as Promise<CommandResult>,
  setSurfaceBackground: (color: string) => ipcRenderer.invoke(IPC.surfaceBackground, color) as Promise<boolean>,
  captureScreen: (quick = true, batch = false, context) =>
    ipcRenderer.invoke(IPC.capture, quick, batch, context) as Promise<CaptureAnswer>,
  cropCapture: (source, rect) => ipcRenderer.invoke(IPC.captureCrop, source, rect) as Promise<CaptureResult>,
  commitCapture: (source, bytes) => ipcRenderer.invoke(IPC.captureCommit, source, bytes) as Promise<CaptureResult>,
  imagePreview: (url) => ipcRenderer.invoke(IPC.imagePreview, url) as Promise<string>,
  report: () => ipcRenderer.invoke(IPC.report) as Promise<LessonReport | null>,
  archiveIndex: (offset) => ipcRenderer.invoke(IPC.archiveIndex, offset) as Promise<ArchiveIndex>,
  archivedLesson: (lessonId) => ipcRenderer.invoke(IPC.archivedLesson, lessonId) as Promise<ArchivedLesson>,
  bank: (query) => ipcRenderer.invoke(IPC.bank, query) as Promise<BankAnswer>,
  onView: (listener) => subscribe<BoardView>(IPC_EVENTS.view, listener),
  onStudentWork: (listener) => subscribe<StudentWorkFrame | null>(IPC_EVENTS.studentWork, listener),
};

contextBridge.exposeInMainWorld('board', api);
