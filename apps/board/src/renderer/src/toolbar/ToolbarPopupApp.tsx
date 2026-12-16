import { useEffect, useRef, useState } from 'react';
import type { BoardCommand, ToolbarPanelKind } from '../../../shared/commands';
import { run, useBoardView } from '../api';
import { ToolbarPanel } from './ToolbarPanel';
import { useToolbarPanelSize } from './useToolbarPanelSize';

export function ToolbarPopupApp() {
  useEffect(() => {
    const escape = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return;
      event.preventDefault();
      event.stopImmediatePropagation();
      void run({ c: 'window.panel', open: false });
    };
    window.addEventListener('keydown', escape, true);
    return () => window.removeEventListener('keydown', escape, true);
  }, []);
  const view = useBoardView();
  const pending = useRef(false);
  const [busy, setBusy] = useState(false);
  const [body, setBody] = useState<HTMLDivElement | null>(null);
  useToolbarPanelSize(body, view);
  if (view === null) return null;
  const perform = async (operation: () => Promise<void>) => {
    if (pending.current) return;
    pending.current = true;
    setBusy(true);
    try {
      await operation();
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  const close = async () => run({ c: 'window.panel', open: false });
  const command = (value: BoardCommand) =>
    void perform(async () => {
      if (await close()) await run(value);
    });
  const inlineCommand = (value: BoardCommand) =>
    void perform(async () => {
      await run(value);
    });
  const panel = (next: ToolbarPanelKind) =>
    void perform(async () => {
      await run({ c: 'window.panel', open: true, panel: next });
    });
  const end = (quit: boolean) =>
    void perform(async () => {
      if (view.lesson !== null && !view.lesson.ended && !(await run({ c: 'lesson.end' }))) return;
      if (quit && !(await run({ c: 'app.quit' }))) return;
      await close();
    });
  return (
    <>
      <ToolbarPanel
        bodyRef={setBody}
        view={view}
        panel={view.window?.toolbar.panel ?? 'more'}
        busy={busy}
        onClose={() =>
          void perform(async () => {
            await close();
          })
        }
        onPanel={panel}
        onCommand={command}
        onInlineCommand={inlineCommand}
        onEnd={end}
      />
    </>
  );
}
