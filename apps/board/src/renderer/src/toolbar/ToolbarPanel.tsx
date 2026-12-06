import { Button } from '@/components/ui/button';
import { Field, FieldLabel } from '@/components/ui/field';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';

import type { BoardView } from '../../../shared/board-view';
import type { BoardCommand, ToolbarPanelKind } from '../../../shared/commands';
import { Sheet } from '../design/components';
import { ThemeControl } from '../design/ThemeControl';
import type { Ref } from 'react';

export function ToolbarPanel({
  view,
  panel,
  busy,
  onClose,
  onPanel,
  onCommand,
  onEnd,
  bodyRef,
}: {
  readonly view: BoardView;
  readonly panel: ToolbarPanelKind;
  readonly busy: boolean;
  readonly onClose: () => void;
  readonly onPanel: (panel: ToolbarPanelKind) => void;
  readonly onCommand: (command: BoardCommand) => void;
  readonly onEnd: (quit: boolean) => void;
  readonly bodyRef: Ref<HTMLDivElement>;
}) {
  const live = view.lesson !== null && !view.lesson.ended;
  if (panel !== 'more')
    return (
      <Sheet
        bodyRef={bodyRef}
        title={panel === 'quit' ? '退出应用？' : '结束本节课？'}
        size="md"
        className="toolbar-popup-sheet"
        windowed
        onClose={onClose}
        footer={
          <div className="row grow">
            <Button variant="secondary" onClick={onClose} disabled={busy}>
              {live ? '继续上课' : '取消'}
            </Button>
            <span className="grow" />
            <Button variant="default" onClick={() => onEnd(panel === 'quit')} disabled={busy}>
              {panel === 'quit' ? (live ? '下课并退出' : '确认退出') : '确认下课'}
            </Button>
          </div>
        }
      >
        {live && (
          <div>
            {view.lesson.counts.joined} 人 · {view.lesson.items.filter((item) => item.status === 'open').length}{' '}
            道题作答中
          </div>
        )}
      </Sheet>
    );
  return (
    <Sheet
      bodyRef={bodyRef}
      title="更多"
      size="md"
      className="toolbar-popup-sheet"
      windowed
      onClose={onClose}
      footer={
        <div className="toolbar-panel-footer">
          <Button variant="secondary" onClick={onClose} disabled={busy}>
            关闭
          </Button>
          <span className="grow" />
          {live && (
            <Button variant="secondary" onClick={() => onPanel('end')} disabled={busy}>
              下课
            </Button>
          )}
          <Button variant="secondary" onClick={() => onPanel('quit')} disabled={busy}>
            退出应用
          </Button>
        </div>
      }
    >
      <ThemeControl />
      <Field>
        <FieldLabel id="toolbar-orientation-label">方向调整</FieldLabel>
        <ToggleGroup
          type="single"
          value={view.window?.toolbar.orientation ?? 'horizontal'}
          onValueChange={(orientation) => {
            if (orientation === 'horizontal' || orientation === 'vertical')
              onCommand({ c: 'window.toolbar.orientation', orientation });
          }}
          aria-labelledby="toolbar-orientation-label"
          variant="outline"
          disabled={busy}
        >
          <ToggleGroupItem value="horizontal">横向</ToggleGroupItem>
          <ToggleGroupItem value="vertical">竖向</ToggleGroupItem>
        </ToggleGroup>
      </Field>
      <div className="toolbar-panel-tools">
        <Button variant="secondary" onClick={() => onCommand({ c: 'window.arrange' })} disabled={busy}>
          画布与练习并排
        </Button>
        {live && view.lesson.projecting && (
          <Button variant="secondary" onClick={() => onCommand({ c: 'scene.clear' })} disabled={busy}>
            停止投屏
          </Button>
        )}
      </div>
      <div className="toolbar-panel-placement" role="group" aria-label="控制条位置">
        {(
          [
            { anchor: 'left', label: '靠左' },
            { anchor: 'center', label: '居中' },
            { anchor: 'right', label: '靠右' },
          ] as const
        ).map(({ anchor, label }) => (
          <Button
            key={anchor}
            variant="secondary"
            onClick={() => onCommand({ c: 'window.anchor', anchor })}
            disabled={busy}
          >
            {label}
          </Button>
        ))}
      </div>
      {(view.window?.displays.length ?? 0) > 1 && (
        <div className="window-options" role="group" aria-label="控制条显示器">
          {view.window!.displays.map((display) => (
            <Button
              key={display.id}
              variant="secondary"
              aria-pressed={display.current}
              onClick={() => onCommand({ c: 'window.move', displayId: display.id })}
              disabled={busy}
            >
              {display.label}
            </Button>
          ))}
        </div>
      )}
    </Sheet>
  );
}
