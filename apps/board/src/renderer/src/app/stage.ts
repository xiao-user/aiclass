// 主窗口当前显示哪一屏，只由课堂状态决定（加上老师"看过了"的本地记号）。纯函数，好测。
import type { BoardView, ItemView } from '../../../shared/board-view';

export type Stage =
  | { readonly kind: 'start' }
  | { readonly kind: 'join' }
  | { readonly kind: 'open'; readonly items: readonly ItemView[] }
  | { readonly kind: 'result'; readonly item: ItemView }
  | { readonly kind: 'buzz' };

export interface Dismissed {
  /** 老师点了「继续」的题。 */
  readonly items: ReadonlySet<string>;
  /** 老师点了「继续」的抢答。 */
  readonly buzzes: ReadonlySet<string>;
}

export function stageOf(view: BoardView, dismissed: Dismissed): Stage {
  const lesson = view.lesson;
  if (lesson === null || lesson.ended) return { kind: 'start' };
  if (lesson.buzz !== null && !dismissed.buzzes.has(lesson.buzz.buzzId)) return { kind: 'buzz' };
  const open = lesson.items.filter((item) => item.status === 'open');
  if (open.length > 0) return { kind: 'open', items: open };
  const pendingResult = lesson.items.find((item) => item.status === 'closed' && !dismissed.items.has(item.itemId));
  if (pendingResult !== undefined) return { kind: 'result', item: pendingResult };
  const latest = [...lesson.items]
    .reverse()
    .find((item) => item.status === 'revealed' && !dismissed.items.has(item.itemId));
  if (latest !== undefined) return { kind: 'result', item: latest };
  return { kind: 'join' };
}
