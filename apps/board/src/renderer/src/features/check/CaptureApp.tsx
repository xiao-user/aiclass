import { useBoardView } from '../../api';
import { QuickCapture } from './QuickCapture';
import { EMPTY_PREPARED } from '../../../../shared/prepared';

export function CaptureApp() {
  const view = useBoardView();
  if (!view?.lastCapture) return null;
  return (
    <QuickCapture
      source={view.lastCapture}
      index={view.preparation}
      prepared={view.prepared ?? EMPTY_PREPARED}
      mm={view.window?.mm ?? 1}
    />
  );
}
