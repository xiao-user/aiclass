// 界面能让主进程做的事。经同一个 IPC 通道发过来，主进程先用 parseCommand 校验形状再执行
// （渲染进程的数据当不可信，安全清单第 17 条）；题目和答案键的细节由中枢按协议 schema 再校验一遍。
import type { AnswerKey, FocusMode, ItemKind, ItemSource, ProblemType, VoidReason } from '@aiclass/classroom-protocol';

/** 老师现场出的题、截屏题、课前备好的题，发出前的样子（itemId 由中枢分配）。 */
export interface ItemDraftInput {
  readonly kind: ItemKind;
  readonly source: ItemSource;
  readonly problemId: string;
  readonly problemType: ProblemType;
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  /** 截屏题：中枢本机的图片地址（capture 返回的）。 */
  readonly figureUrls: readonly string[];
  readonly kp: readonly string[];
  readonly difficulty: number;
  readonly aiGenerated: boolean;
  readonly key: AnswerKey;
  readonly solution?: string;
}

export type BoardCommand =
  | { readonly c: 'roster.set'; readonly className: string; readonly text: string }
  | { readonly c: 'lesson.start'; readonly title: string }
  | { readonly c: 'lesson.resume' }
  | { readonly c: 'lesson.end' }
  | { readonly c: 'join.confirm'; readonly pendingId: string; readonly accept: boolean }
  /** 把加入链接放进剪贴板（学生端在模拟器里没有相机时粘贴用）。 */
  | { readonly c: 'join.copyLink' }
  | {
      readonly c: 'items.open';
      readonly drafts: readonly ItemDraftInput[];
      readonly allowChange: boolean;
      readonly timerSeconds: number | null;
    }
  | { readonly c: 'items.close' }
  | { readonly c: 'item.reveal'; readonly itemId: string; readonly countLate: readonly string[] }
  | { readonly c: 'item.correct'; readonly itemId: string; readonly key: AnswerKey }
  | { readonly c: 'item.void'; readonly itemId: string; readonly reason: VoidReason }
  | { readonly c: 'focus.set'; readonly mode: FocusMode; readonly message: string | null }
  | { readonly c: 'timer.set'; readonly seconds: number | null; readonly label: string | null }
  | { readonly c: 'pick'; readonly fromHands: boolean }
  | { readonly c: 'buzz.open'; readonly excludeWinners: boolean }
  | { readonly c: 'buzz.cancel' }
  | { readonly c: 'view.start'; readonly ref: string }
  | { readonly c: 'view.stop' }
  | { readonly c: 'share.start'; readonly refs: readonly string[]; readonly anonymous: boolean }
  | { readonly c: 'share.stop' }
  | { readonly c: 'practice.suggest'; readonly kp: string }
  | { readonly c: 'scene.clear' }
  /** 网关地址和大屏令牌（课前取题、取答案键用）。 */
  | { readonly c: 'gateway.set'; readonly url: string; readonly token: string }
  | { readonly c: 'window.mode'; readonly mode: 'toolbar' | 'full' };

export type CommandResult = { readonly ok: true } | { readonly ok: false; readonly error: string };

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const isString = (value: unknown, max = 4000): value is string => typeof value === 'string' && value.length <= max;
const isStringArray = (value: unknown, maxItems: number, maxLength = 64): value is string[] =>
  Array.isArray(value) && value.length <= maxItems && value.every((item) => isString(item, maxLength));
const isBool = (value: unknown): value is boolean => typeof value === 'boolean';
const oneOf = <T extends string>(value: unknown, options: readonly T[]): value is T =>
  typeof value === 'string' && (options as readonly string[]).includes(value);

const FOCUS: readonly FocusMode[] = ['locked', 'answering', 'free'];
const VOID: readonly VoidReason[] = ['wrong_key', 'wrong_item', 'other'];
const KINDS: readonly ItemKind[] = ['choice', 'multi_choice', 'true_false', 'number', 'expression', 'subjective'];
const SOURCES: readonly ItemSource[] = ['bank', 'screenshot', 'teacher', 'ai_variant'];
const PROBLEM_TYPES: readonly ProblemType[] = ['choice', 'fill', 'solve'];

function isDraft(value: unknown): value is ItemDraftInput {
  if (!isRecord(value)) return false;
  return (
    oneOf(value['kind'], KINDS) &&
    oneOf(value['source'], SOURCES) &&
    isString(value['problemId'], 64) &&
    oneOf(value['problemType'], PROBLEM_TYPES) &&
    isString(value['stem']) &&
    Array.isArray(value['options']) &&
    value['options'].length <= 8 &&
    value['options'].every(
      (option) => isRecord(option) && isString(option['key'], 1) && isString(option['text'], 500),
    ) &&
    isStringArray(value['figureUrls'], 6, 128) &&
    isStringArray(value['kp'], 3) &&
    typeof value['difficulty'] === 'number' &&
    isBool(value['aiGenerated']) &&
    isRecord(value['key']) &&
    (value['solution'] === undefined || isString(value['solution']))
  );
}

/** 不认识或形状不对的命令返回 undefined。 */
export function parseCommand(value: unknown): BoardCommand | undefined {
  if (!isRecord(value) || typeof value['c'] !== 'string') return undefined;
  const v = value;
  switch (v['c']) {
    case 'roster.set':
      return isString(v['className'], 40) && isString(v['text'], 20_000) ? (v as BoardCommand) : undefined;
    case 'lesson.start':
      return isString(v['title'], 40) ? (v as BoardCommand) : undefined;
    case 'lesson.resume':
    case 'lesson.end':
    case 'items.close':
    case 'buzz.cancel':
    case 'view.stop':
    case 'share.stop':
    case 'scene.clear':
    case 'join.copyLink':
      return v as BoardCommand;
    case 'join.confirm':
      return isString(v['pendingId'], 32) && isBool(v['accept']) ? (v as BoardCommand) : undefined;
    case 'items.open':
      return Array.isArray(v['drafts']) &&
        v['drafts'].length >= 1 &&
        v['drafts'].length <= 8 &&
        v['drafts'].every(isDraft) &&
        isBool(v['allowChange']) &&
        (v['timerSeconds'] === null ||
          (typeof v['timerSeconds'] === 'number' && v['timerSeconds'] > 0 && v['timerSeconds'] <= 3600))
        ? (v as BoardCommand)
        : undefined;
    case 'item.reveal':
      return isString(v['itemId'], 40) && isStringArray(v['countLate'], 60) ? (v as BoardCommand) : undefined;
    case 'item.correct':
      return isString(v['itemId'], 40) && isRecord(v['key']) ? (v as BoardCommand) : undefined;
    case 'item.void':
      return isString(v['itemId'], 40) && oneOf(v['reason'], VOID) ? (v as BoardCommand) : undefined;
    case 'focus.set':
      return oneOf(v['mode'], FOCUS) && (v['message'] === null || isString(v['message'], 40))
        ? (v as BoardCommand)
        : undefined;
    case 'timer.set':
      return (v['seconds'] === null ||
        (typeof v['seconds'] === 'number' && v['seconds'] > 0 && v['seconds'] <= 3600)) &&
        (v['label'] === null || isString(v['label'], 20))
        ? (v as BoardCommand)
        : undefined;
    case 'pick':
      return isBool(v['fromHands']) ? (v as BoardCommand) : undefined;
    case 'buzz.open':
      return isBool(v['excludeWinners']) ? (v as BoardCommand) : undefined;
    case 'view.start':
      return isString(v['ref'], 32) ? (v as BoardCommand) : undefined;
    case 'share.start':
      return isStringArray(v['refs'], 4, 32) && isBool(v['anonymous']) ? (v as BoardCommand) : undefined;
    case 'practice.suggest':
      return isString(v['kp'], 64) ? (v as BoardCommand) : undefined;
    case 'gateway.set':
      return isString(v['url'], 200) && isString(v['token'], 200) ? (v as BoardCommand) : undefined;
    case 'window.mode':
      return oneOf(v['mode'], ['toolbar', 'full'] as const) ? (v as BoardCommand) : undefined;
    default:
      return undefined;
  }
}
