import type { AnswerKey, FocusMode, ItemKind, ItemSource, ProblemType, VoidReason } from '@aiclass/classroom-protocol';
import { MAX_ROSTER_TEXT } from './roster-input';

export interface ItemDraftInput {
  readonly kind: ItemKind;
  readonly source: ItemSource;
  readonly problemId: string;
  readonly printedNumber?: number;
  readonly problemType: ProblemType;
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  readonly figureUrls: readonly string[];
  readonly kp: readonly string[];
  readonly difficulty: number;
  readonly aiGenerated: boolean;
  readonly key: AnswerKey;
  readonly solution?: string;
}

export type WindowMode = 'toolbar' | 'full' | 'windowed';
export const CONTENT_WINDOW_KINDS = ['classroom', 'quiz', 'interactive', 'canvas', 'timer'] as const;
export type ContentWindowKind = (typeof CONTENT_WINDOW_KINDS)[number];
export const WINDOW_KINDS = [...CONTENT_WINDOW_KINDS, 'toolbar'] as const;
export type WindowKind = (typeof WINDOW_KINDS)[number];
export type WindowRole = WindowKind | 'toolbar-panel' | 'capture';
export type ToolbarPanelKind = 'more' | 'end' | 'quit';
export type ToolbarOrientation = 'horizontal' | 'vertical';

export type BoardCommand =
  | { readonly c: 'prepared.review' }
  | {
      readonly c: 'prepared.create';
      readonly name: string;
      readonly module?: import('./prepared').PracticeModule;
      readonly subject?: string;
    }
  | { readonly c: 'prepared.select'; readonly folderId: string }
  | { readonly c: 'prepared.rename'; readonly folderId: string; readonly name: string }
  | { readonly c: 'prepared.delete'; readonly folderId: string }
  | {
      readonly c: 'prepared.save';
      readonly at?: number;
      readonly folderId?: string;
      readonly revision?: number;
      readonly value: import('./prepared').PreparedSet;
    }
  | {
      readonly c: 'prepared.publish';
      readonly folderId: string;
      readonly startLesson?: boolean;
      readonly problemIds?: readonly string[];
    }
  | { readonly c: 'capture.finish' }
  | { readonly c: 'capture.ready'; readonly at: number }
  | { readonly c: 'capture.pause'; readonly at: number }
  | { readonly c: 'capture.resume'; readonly at: number }
  | { readonly c: 'class.select'; readonly school: string; readonly grade: string; readonly className: string }
  | { readonly c: 'roster.set'; readonly className?: string; readonly text: string }
  | { readonly c: 'lesson.start'; readonly title: string }
  | { readonly c: 'lesson.resume' }
  | { readonly c: 'lesson.end' }
  | { readonly c: 'join.confirm'; readonly pendingId: string; readonly accept: boolean }
  | { readonly c: 'join.copyLink' }
  | {
      readonly c: 'items.open';
      readonly drafts: readonly ItemDraftInput[];
      readonly exerciseTitle?: string;
      readonly allowChange: boolean;
      readonly timerSeconds: number | null;
    }
  | { readonly c: 'items.close' }
  | { readonly c: 'item.reveal'; readonly itemId: string; readonly countLate: readonly string[] }
  | { readonly c: 'item.correct'; readonly itemId: string; readonly key: AnswerKey }
  | { readonly c: 'item.void'; readonly itemId: string; readonly reason: VoidReason }
  | { readonly c: 'focus.set'; readonly mode: FocusMode; readonly message: string | null }
  | { readonly c: 'timer.set'; readonly seconds: number | null; readonly label: string | null }
  | { readonly c: 'timer.pause' | 'timer.resume' }
  | { readonly c: 'pick'; readonly fromHands: boolean }
  | { readonly c: 'buzz.open'; readonly excludeWinners: boolean }
  | { readonly c: 'buzz.cancel' }
  | { readonly c: 'view.start'; readonly ref: string }
  | { readonly c: 'view.stop' }
  | { readonly c: 'share.start'; readonly refs: readonly string[]; readonly anonymous: boolean }
  | { readonly c: 'share.stop' }
  | { readonly c: 'practice.suggest'; readonly kp: string }
  | { readonly c: 'scene.clear' }
  | { readonly c: 'screen.start' }
  | { readonly c: 'gateway.set'; readonly url: string; readonly token: string }
  | { readonly c: 'window.toggle'; readonly kind: ContentWindowKind }
  | { readonly c: 'window.open'; readonly kind: WindowKind }
  | { readonly c: 'window.toolbar'; readonly folded: boolean }
  | { readonly c: 'window.toolbar.orientation'; readonly orientation: ToolbarOrientation }
  | { readonly c: 'window.anchor'; readonly anchor: 'left' | 'center' | 'right' }
  | { readonly c: 'window.panel'; readonly open: boolean; readonly panel?: ToolbarPanelKind; readonly anchor?: number }
  | {
      readonly c: 'window.panel.size';
      readonly panel: ToolbarPanelKind;
      readonly width: number;
      readonly height: number;
    }
  | { readonly c: 'window.hide' }
  | { readonly c: 'window.return' }
  | { readonly c: 'window.place'; readonly side: 'left' | 'right' }
  | { readonly c: 'window.arrange' }
  | { readonly c: 'window.mode'; readonly mode: WindowMode }
  | { readonly c: 'window.move'; readonly displayId: number }
  | { readonly c: 'app.update.check' }
  | { readonly c: 'app.update.install' }
  | { readonly c: 'app.logs.open' }
  | { readonly c: 'app.account.switch' }
  | { readonly c: 'app.quit' };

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
    (value['printedNumber'] === undefined ||
      (typeof value['printedNumber'] === 'number' &&
        Number.isInteger(value['printedNumber']) &&
        value['printedNumber'] >= 1 &&
        value['printedNumber'] <= 9999)) &&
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

export function parsePreparedSet(value: unknown): import('./prepared').PreparedSet | undefined {
  if (
    !isRecord(value) ||
    !Array.isArray(value['drafts']) ||
    value['drafts'].length > 100 ||
    !value['drafts'].every(isDraft) ||
    !isBool(value['allowChange']) ||
    !(
      value['timerSeconds'] === null ||
      (Number.isInteger(value['timerSeconds']) &&
        (value['timerSeconds'] as number) > 0 &&
        (value['timerSeconds'] as number) <= 3600)
    )
  )
    return undefined;
  const ids = value['drafts'].map((draft: ItemDraftInput) => draft.problemId);
  return new Set(ids).size === ids.length ? (value as unknown as import('./prepared').PreparedSet) : undefined;
}

export function parseCommand(value: unknown): BoardCommand | undefined {
  if (!isRecord(value) || typeof value['c'] !== 'string') return undefined;
  const v = value;
  switch (v['c']) {
    case 'prepared.review':
      return { c: 'prepared.review' };
    case 'prepared.create':
      return isString(v['name'], 80) &&
        v['name'].trim().length > 0 &&
        (v['module'] === undefined || oneOf(v['module'], ['quiz', 'interactive'] as const)) &&
        (v['subject'] === undefined || isString(v['subject'], 32))
        ? (v as BoardCommand)
        : undefined;
    case 'prepared.select':
    case 'prepared.delete':
      return isString(v['folderId'], 64) && v['folderId'].length > 0 ? (v as BoardCommand) : undefined;
    case 'prepared.rename':
      return isString(v['folderId'], 64) &&
        v['folderId'].length > 0 &&
        isString(v['name'], 80) &&
        v['name'].trim().length > 0
        ? (v as BoardCommand)
        : undefined;
    case 'prepared.save': {
      const prepared = parsePreparedSet(v['value']);
      return prepared &&
        (v['folderId'] === undefined || (isString(v['folderId'], 64) && v['folderId'].length > 0)) &&
        (v['at'] === undefined
          ? isString(v['folderId'], 64) && v['folderId'].length > 0
          : Number.isSafeInteger(v['at']) && (v['at'] as number) > 0) &&
        (v['revision'] === undefined || (Number.isSafeInteger(v['revision']) && (v['revision'] as number) >= 0))
        ? (v as BoardCommand)
        : undefined;
    }
    case 'prepared.publish':
      return isString(v['folderId'], 64) &&
        v['folderId'].length > 0 &&
        (v['startLesson'] === undefined || isBool(v['startLesson'])) &&
        (v['problemIds'] === undefined ||
          (isStringArray(v['problemIds'], 100, 64) &&
            v['problemIds'].length > 0 &&
            v['problemIds'].every((id) => id.length > 0)))
        ? (v as BoardCommand)
        : undefined;
    case 'capture.finish':
      return { c: 'capture.finish' };
    case 'capture.ready':
    case 'capture.pause':
    case 'capture.resume':
      return typeof v['at'] === 'number' && Number.isSafeInteger(v['at']) && v['at'] > 0
        ? { c: v['c'], at: v['at'] }
        : undefined;
    case 'class.select':
      return isString(v['school'], 80) &&
        isString(v['className'], 80) &&
        oneOf(v['grade'], ['grade7', 'grade8', 'grade9'] as const)
        ? (v as BoardCommand)
        : undefined;
    case 'roster.set':
      return (v['className'] === undefined || isString(v['className'], 40)) && isString(v['text'], MAX_ROSTER_TEXT)
        ? (v as BoardCommand)
        : undefined;
    case 'lesson.start':
      return isString(v['title'], 40) ? (v as BoardCommand) : undefined;
    case 'window.hide':
    case 'window.return':
    case 'window.arrange':
    case 'lesson.resume':
    case 'lesson.end':
    case 'items.close':
    case 'buzz.cancel':
    case 'view.stop':
    case 'share.stop':
    case 'screen.start':
    case 'scene.clear':
    case 'join.copyLink':
      return v as BoardCommand;
    case 'join.confirm':
      return isString(v['pendingId'], 32) && isBool(v['accept']) ? (v as BoardCommand) : undefined;
    case 'items.open':
      return Array.isArray(v['drafts']) &&
        v['drafts'].length >= 1 &&
        v['drafts'].length <= 100 &&
        v['drafts'].every(isDraft) &&
        (v['exerciseTitle'] === undefined || isString(v['exerciseTitle'], 80)) &&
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
    case 'timer.pause':
    case 'timer.resume':
      return { c: v['c'] };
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
    case 'window.toolbar':
      return isBool(v['folded']) ? (v as BoardCommand) : undefined;
    case 'window.toolbar.orientation':
      return oneOf(v['orientation'], ['horizontal', 'vertical'] as const) ? (v as BoardCommand) : undefined;
    case 'window.anchor':
      return oneOf(v['anchor'], ['left', 'center', 'right'] as const) ? (v as BoardCommand) : undefined;
    case 'window.panel':
      return isBool(v['open']) &&
        (v['anchor'] === undefined ||
          (typeof v['anchor'] === 'number' && Number.isFinite(v['anchor']) && v['anchor'] >= 0 && v['anchor'] <= 1)) &&
        (v['panel'] === undefined || oneOf(v['panel'], ['more', 'end', 'quit'] as const))
        ? (v as BoardCommand)
        : undefined;
    case 'window.panel.size':
      return oneOf(v['panel'], ['more', 'end', 'quit'] as const) &&
        typeof v['width'] === 'number' &&
        Number.isSafeInteger(v['width']) &&
        v['width'] > 0 &&
        typeof v['height'] === 'number' &&
        Number.isSafeInteger(v['height']) &&
        v['height'] > 0
        ? (v as BoardCommand)
        : undefined;
    case 'window.toggle':
      return oneOf(v['kind'], CONTENT_WINDOW_KINDS) ? (v as BoardCommand) : undefined;
    case 'window.open':
      return oneOf(v['kind'], WINDOW_KINDS) ? (v as BoardCommand) : undefined;
    case 'window.place':
      return oneOf(v['side'], ['left', 'right'] as const) ? (v as BoardCommand) : undefined;
    case 'window.move':
      return typeof v['displayId'] === 'number' && Number.isSafeInteger(v['displayId'])
        ? (v as BoardCommand)
        : undefined;
    case 'app.update.check':
    case 'app.update.install':
    case 'app.logs.open':
    case 'app.account.switch':
    case 'app.quit':
      return v as BoardCommand;
    case 'window.mode':
      return oneOf(v['mode'], ['toolbar', 'full', 'windowed'] as const) ? (v as BoardCommand) : undefined;
    default:
      return undefined;
  }
}
