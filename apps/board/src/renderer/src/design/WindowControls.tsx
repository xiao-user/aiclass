import { Button } from '@/components/ui/button';
import { Popover, PopoverTrigger, PopoverContent } from '@/components/ui/popover';
import { IconArrowsAllSides, IconMinusMedium, IconWindowApp } from '@/design/icons';

import { useRef, useState } from 'react';
import type { BoardView } from '../../../shared/board-view';
import type { BoardCommand } from '../../../shared/commands';
import { run } from '../api';

export function WindowDragHint() {
  return (
    <span className="window-drag" title="拖动窗口">
      移动窗口
    </span>
  );
}

export function WindowControls({ view, compact = false }: { readonly view: BoardView; readonly compact?: boolean }) {
  const [open, setOpen] = useState(false);
  const controlsRef = useRef<HTMLDivElement>(null);
  const [canvasRoot, setCanvasRoot] = useState<Element | null>(null);
  const act = (command: BoardCommand) => {
    setOpen(false);
    void run(command);
  };
  return (
    <div ref={controlsRef} className={compact ? 'canvas-window-controls' : 'window-controls'}>
      {compact ? (
        <Button asChild variant="secondary" size="icon-lg" className="canvas-window-move">
          <span aria-label="移动窗口" title="拖动窗口">
            <IconArrowsAllSides aria-hidden="true" />
          </span>
        </Button>
      ) : (
        <WindowDragHint />
      )}
      <Popover
        onOpenChange={(next) => {
          if (compact) setCanvasRoot(controlsRef.current?.closest('.excalidraw') ?? null);
          setOpen(next);
        }}
        open={open}
      >
        <PopoverTrigger asChild>
          <Button variant="secondary" aria-label="窗口" size={compact ? 'icon-lg' : 'lg'}>
            {compact ? <IconWindowApp aria-hidden="true" /> : '窗口'}
          </Button>
        </PopoverTrigger>
        <PopoverContent
          className="window-popover window-popover-content"
          {...(canvasRoot ? { container: canvasRoot } : {})}
          side="top"
          align="end"
          sideOffset={8}
          aria-label="窗口"
        >
          <Button
            variant="secondary"
            onClick={() => act({ c: 'window.mode', mode: view.window?.mode === 'full' ? 'windowed' : 'full' })}
          >
            {view.window?.mode === 'full' ? '还原窗口' : '铺满屏幕'}
          </Button>
          {(['left', 'right'] as const).map((side) => (
            <Button key={side} variant="secondary" onClick={() => act({ c: 'window.place', side })}>
              {side === 'left' ? '靠左' : '靠右'}
            </Button>
          ))}
          {(view.window?.displays.length ?? 0) > 1 &&
            view.window!.displays.map((display) => (
              <Button
                key={display.id}
                variant="secondary"
                aria-pressed={display.current}
                onClick={() => act({ c: 'window.move', displayId: display.id })}
              >
                {display.label}
              </Button>
            ))}
        </PopoverContent>
      </Popover>
      <Button
        variant="secondary"
        aria-label="收起"
        onClick={() => void run({ c: 'window.hide' })}
        size={compact ? 'icon-lg' : 'lg'}
      >
        {compact ? <IconMinusMedium aria-hidden="true" /> : '收起'}
      </Button>
    </div>
  );
}
