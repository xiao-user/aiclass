import { useBoardView } from '../../api';
import { WindowControls } from '../../design/WindowControls';
import { CanvasBoard } from './CanvasBoard';

export function CanvasApp() {
  const view = useBoardView();
  if (view === null) return null;
  const scope = view.lesson?.lessonId ?? 'scratch';
  return (
    <>
      <CanvasBoard
        key={scope}
        scope={scope}
        lesson={view.lesson}
        windowControls={<WindowControls view={view} compact />}
      />
    </>
  );
}
