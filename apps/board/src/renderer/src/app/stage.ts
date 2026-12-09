import type { BoardView, ItemView } from '../../../shared/board-view';

export type Stage =
  | { readonly kind: 'start' }
  | { readonly kind: 'join' }
  | { readonly kind: 'open'; readonly items: readonly ItemView[] }
  | { readonly kind: 'buzz' };

export function stageOf(view: BoardView, dismissedBuzzes: ReadonlySet<string>): Stage {
  const lesson = view.lesson;
  if (lesson === null || lesson.ended) return { kind: 'start' };
  if (lesson.buzz !== null && !dismissedBuzzes.has(lesson.buzz.buzzId)) return { kind: 'buzz' };
  const open = lesson.items.filter((item) => item.status === 'open');
  if (open.length > 0) return { kind: 'open', items: open };
  return { kind: 'join' };
}
