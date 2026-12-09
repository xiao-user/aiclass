import type { BoardView } from '../../../shared/board-view';
import { folderModule, type PracticeModule } from '../../../shared/prepared';

export interface ToolbarTask {
  readonly label: string;
  readonly detail: string;
  readonly target: 'classroom' | PracticeModule;
  readonly collect: boolean;
  readonly primary: boolean;
}

function activePracticeTarget(view: BoardView): PracticeModule {
  const active = view.preparation?.folders.find((item) => item.id === view.preparation?.activeId);
  return folderModule(active);
}

export function toolbarTask(view: BoardView): ToolbarTask | null {
  const lesson = view.lesson;
  if (lesson === null || lesson.ended)
    return { label: '上课', detail: '', target: 'classroom', collect: false, primary: false };
  if (lesson.buzz !== null && lesson.buzz.phase !== 'closed')
    return { label: '查看抢答', detail: '抢答中', target: 'classroom', collect: false, primary: true };
  const target = activePracticeTarget(view);
  const open = lesson.items.filter((item) => item.status === 'open');
  if (open.length > 0) {
    const submitted = open.reduce((sum, item) => sum + item.submitted, 0);
    return {
      label: '收卷',
      detail: `已交 ${submitted}/${lesson.counts.joined * open.length}`,
      target,
      collect: true,
      primary: true,
    };
  }
  return null;
}
