// 主进程、预加载和界面共用的 IPC 约定。
// 界面 → 主进程只用 invoke（请求-应答）；主进程 → 界面只推这里列出的两种事件，预加载包一层再交给页面。
import type { BoardView, LessonReport, StudentWorkFrame } from './board-view';
import type { BoardCommand, CommandResult, ItemDraftInput } from './commands';

export const IPC = {
  getInfo: 'board:get-info',
  getView: 'board:get-view',
  command: 'board:command',
  capture: 'board:capture',
  report: 'board:report',
  setScene: 'board:set-scene',
  bank: 'board:bank',
} as const;

export const IPC_EVENTS = {
  view: 'board:view',
  studentWork: 'board:student-work',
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

/** 题库（课前备好的题，F 第 7.1 节）：主进程替界面问网关，界面不联网。 */
export type BankQuery =
  | { readonly q: 'kps' }
  | { readonly q: 'list'; readonly kp: string; readonly type: 'choice' | 'fill'; readonly offset: number }
  | { readonly q: 'prepare'; readonly ids: readonly string[] };

export interface BankListItem {
  readonly id: string;
  readonly type: 'choice' | 'fill' | 'solve';
  /** 题干的开头（列表里只显示一两行）。 */
  readonly stem: string;
  readonly figures: number;
}

export type BankAnswer =
  | { readonly ok: true; readonly q: 'kps'; readonly kps: readonly { kp: string; choice: number; fill: number }[] }
  | { readonly ok: true; readonly q: 'list'; readonly total: number; readonly problems: readonly BankListItem[] }
  | {
      readonly ok: true;
      readonly q: 'prepare';
      readonly drafts: readonly ItemDraftInput[];
      readonly failed: readonly string[];
    }
  | { readonly ok: false; readonly error: string };

/** 不认识或形状不对的查询返回 undefined（渲染进程的数据当不可信）。 */
export function parseBankQuery(value: unknown): BankQuery | undefined {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return undefined;
  const v = value as Record<string, unknown>;
  const id = (x: unknown) => typeof x === 'string' && x.length > 0 && x.length <= 64;
  switch (v['q']) {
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

/** 预加载脚本挂在 window.board 上的接口。 */
export interface BoardApi {
  getInfo(): Promise<BoardInfo>;
  getView(): Promise<BoardView>;
  command(command: BoardCommand): Promise<CommandResult>;
  /** 截下当前屏幕（先藏起大屏端自己的窗口），存进中枢，返回图片地址。 */
  captureScreen(): Promise<CaptureResult | null>;
  report(): Promise<LessonReport | null>;
  /** 投屏：把画布页面（PNG）推给学生端。 */
  setScene(png: Uint8Array, width: number, height: number, follow: boolean): Promise<CommandResult>;
  /** 题库：知识点、题目列表、按题号准备好发题的草稿（含答案键和配图）。 */
  bank(query: BankQuery): Promise<BankAnswer>;
  onView(listener: (view: BoardView) => void): () => void;
  onStudentWork(listener: (frame: StudentWorkFrame) => void): () => void;
}
