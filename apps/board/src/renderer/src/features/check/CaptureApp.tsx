import { useBoardView } from '../../api';
import { QuickCapture } from './QuickCapture';
import { EMPTY_PREPARED } from '../../../../shared/prepared';

export function CaptureApp() {
  const view = useBoardView();
  if (!view?.lastCapture) return null;
  return (
    <>
      <QuickCapture
        key={view.lastCapture.folderId}
        source={view.lastCapture}
        editorId={view.captureEditor?.at ?? null}
        index={view.preparation}
        prepared={view.prepared ?? EMPTY_PREPARED}
        canPublish={
          view.lesson !== null && !view.lesson.ended && !view.lesson.items.some((item) => item.status === 'open')
        }
      />
    </>
  );
}
