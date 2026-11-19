import type { BoardView } from '../../../shared/board-view';

export interface ToolbarTask {
  readonly label: string;
  readonly detail: string;
  readonly target: 'classroom' | 'practice';
  readonly collect: boolean;
  readonly primary: boolean;
}
export function toolbarTask(view: BoardView): ToolbarTask | null {
  const lesson = view.lesson;
  if (lesson === null || lesson.ended)
    return { label: '上课', detail: '', target: 'classroom', collect: false, primary: false };
  if (lesson.buzz !== null && lesson.buzz.phase !== 'closed')
    return { label: '查看抢答', detail: '抢答中', target: 'classroom', collect: false, primary: true };
  const open = lesson.items.filter((item) => item.status === 'open');
  if (open.length > 0) {
    const submitted = open.reduce((sum, item) => sum + item.submitted, 0);
    return {
      label: '收卷',
      detail: `已交 ${submitted}/${lesson.counts.joined * open.length}`,
      target: 'practice',
      collect: true,
      primary: true,
    };
  }
  if (lesson.items.some((item) => item.status === 'closed'))
    return { label: '查看结果', detail: '已收卷', target: 'practice', collect: false, primary: true };
  return null;
}
