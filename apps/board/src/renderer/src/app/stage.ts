import type { BoardView, ItemView } from '../../../shared/board-view';

export type Stage =
  | { readonly kind: 'start' }
  | { readonly kind: 'join' }
  | { readonly kind: 'open'; readonly items: readonly ItemView[] }
  | { readonly kind: 'result'; readonly item: ItemView }
  | { readonly kind: 'buzz' };

export interface Dismissed {
  readonly items: ReadonlySet<string>;
  readonly buzzes: ReadonlySet<string>;
}

export function stageOf(view: BoardView, dismissed: Dismissed, surface: 'classroom' | 'practice' = 'classroom'): Stage {
  const lesson = view.lesson;
  if (lesson === null || lesson.ended) return { kind: 'start' };
  if (
    lesson.buzz !== null &&
    !dismissed.buzzes.has(lesson.buzz.buzzId) &&
    (surface === 'classroom' || lesson.buzz.phase !== 'closed')
  )
    return { kind: 'buzz' };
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
