import type { CanvasDelivery, CanvasImage } from './canvas-inbox';
import type { ArchiveIndex, ArchivedLesson } from './exercise-archive';
import type { CaptureSelection } from './capture';
import type { BoardView, LessonReport, StudentWorkFrame } from './board-view';
import type { BoardCommand, CommandResult, ItemDraftInput } from './commands';

export const IPC = {
  getInfo: 'board:get-info',
  connectCloud: 'board:connect-cloud',
  getView: 'board:get-view',
  command: 'board:command',
  surfaceBackground: 'board:surface-background',
  capture: 'board:capture',
  captureCrop: 'board:capture-crop',
  captureCommit: 'board:capture-commit',
  imagePreview: 'board:image-preview',
  report: 'board:report',
  archiveIndex: 'board:archive-index',
  archivedLesson: 'board:archived-lesson',
  bank: 'board:bank',
  canvasSend: 'board:canvas-send',
  canvasInbox: 'board:canvas-inbox',
  canvasAck: 'board:canvas-ack',
} as const;

export const IPC_EVENTS = {
  view: 'board:view',
  studentWork: 'board:student-work',
  canvasInbox: 'board:canvas-inbox-changed',
} as const;

export interface BoardInfo {
  readonly appVersion: string;
  readonly electronVersion: string;
  readonly chromeVersion: string;
  readonly platform: string;
  readonly protocolVersion: number;
  readonly specVersion: string;
}

export interface CaptureResult {
  readonly url: string;
  readonly width: number;
  readonly height: number;
}

export type CaptureAnswer =
  { readonly ok: true; readonly image: CaptureResult | null } | { readonly ok: false; readonly error: string };

export type BankQuery =
  | { readonly q: 'classes' }
  | { readonly q: 'kps' }
  | { readonly q: 'list'; readonly kp: string; readonly type: 'choice' | 'fill'; readonly offset: number }
  | { readonly q: 'prepare'; readonly ids: readonly string[] };

export interface DiscoveredClass {
  readonly school: string;
  readonly grade: string;
  readonly className: string;
  readonly students: readonly { readonly deviceId: string; readonly seat: string; readonly name: string }[];
}

export interface BankListItem {
  readonly id: string;
  readonly type: 'choice' | 'fill' | 'solve';
  readonly stem: string;
  readonly figures: number;
  readonly options?: readonly { readonly key: string; readonly text: string }[];
}

export type BankAnswer =
  | { readonly ok: true; readonly q: 'classes'; readonly classes: readonly DiscoveredClass[] }
  | { readonly ok: true; readonly q: 'kps'; readonly kps: readonly { kp: string; choice: number; fill: number }[] }
  | { readonly ok: true; readonly q: 'list'; readonly total: number; readonly problems: readonly BankListItem[] }
  | {
      readonly ok: true;
      readonly q: 'prepare';
      readonly drafts: readonly ItemDraftInput[];
      readonly failed: readonly string[];
    }
  | { readonly ok: false; readonly error: string };

export function parseBankQuery(value: unknown): BankQuery | undefined {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return undefined;
  const v = value as Record<string, unknown>;
  const id = (x: unknown) => typeof x === 'string' && x.length > 0 && x.length <= 64;
  switch (v['q']) {
    case 'classes':
      return { q: 'classes' };
    case 'kps':
      return { q: 'kps' };
    case 'list':
      return id(v['kp']) &&
        (v['type'] === 'choice' || v['type'] === 'fill') &&
        Number.isInteger(v['offset']) &&
        (v['offset'] as number) >= 0 &&
        (v['offset'] as number) <= 10_000
        ? { q: 'list', kp: v['kp'] as string, type: v['type'], offset: v['offset'] as number }
        : undefined;
    case 'prepare':
      return Array.isArray(v['ids']) && v['ids'].length >= 1 && v['ids'].length <= 8 && v['ids'].every(id)
        ? { q: 'prepare', ids: v['ids'] as string[] }
        : undefined;
    default:
      return undefined;
  }
}

export interface CaptureContext {
  readonly subject?: string;
  readonly preferDaily?: boolean;
}

export interface BoardApi {
  connectCloud(classroomToken: string, gatewayToken: string): Promise<CommandResult>;
  canvasSend(scope: string, image: CanvasImage): Promise<CommandResult>;
  canvasInbox(scope: string): Promise<readonly CanvasDelivery[]>;
  canvasAck(scope: string, ids: readonly string[]): Promise<void>;
  onCanvasInbox(listener: (scope: string) => void): () => void;
  getInfo(): Promise<BoardInfo>;
  getView(): Promise<BoardView>;
  command(command: BoardCommand): Promise<CommandResult>;
  setSurfaceBackground(color: string): Promise<boolean>;
  captureScreen(quick?: boolean, batch?: boolean, context?: CaptureContext): Promise<CaptureAnswer>;
  cropCapture(source: { readonly at: number }, rect: CaptureSelection): Promise<CaptureResult | null>;
  commitCapture(source: { readonly at: number }, bytes: Uint8Array): Promise<CaptureResult>;
  imagePreview(url: string): Promise<string>;
  report(): Promise<LessonReport | null>;
  archiveIndex(offset: number): Promise<ArchiveIndex>;
  archivedLesson(lessonId: string): Promise<ArchivedLesson>;
  bank(query: BankQuery): Promise<BankAnswer>;
  onView(listener: (view: BoardView) => void): () => void;
  onStudentWork(listener: (frame: StudentWorkFrame | null) => void): () => void;
}
