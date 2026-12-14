import { Button } from '@/components/ui/button';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconStop, IconWindowApp } from '@/design/icons';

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
  const displays = view.window?.displays ?? [];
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
          <Button variant="ghost" onClick={onClose} disabled={busy}>
            关闭
          </Button>
          <span className="grow" />
          {live && (
            <Button variant="outline" onClick={() => onPanel('end')} disabled={busy}>
              下课
            </Button>
          )}
          <Button variant="destructive" onClick={() => onPanel('quit')} disabled={busy}>
            退出应用
          </Button>
        </div>
      }
    >
      <div className="flex flex-col gap-3">
        <div className="divide-y divide-line/70 overflow-hidden rounded-xl border border-line/80 bg-paper/70">
          <ThemeControl inline />
          <div className="flex items-center justify-between gap-3 px-3.5 py-2.5">
            <span id="toolbar-orientation-label" className="text-sm font-medium text-ink">
              控制条方向
            </span>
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
          </div>
          <div className="flex items-center justify-between gap-3 px-3.5 py-2.5">
            <span className="text-sm font-medium text-ink">停靠位置</span>
            <div className="flex items-center gap-1.5" role="group" aria-label="控制条位置">
              {(
                [
                  { anchor: 'left', label: '靠左' },
                  { anchor: 'center', label: '居中' },
                  { anchor: 'right', label: '靠右' },
                ] as const
              ).map(({ anchor, label }) => (
                <Button
                  key={anchor}
                  variant="outline"
                  onClick={() => onCommand({ c: 'window.anchor', anchor })}
                  disabled={busy}
                >
                  {label}
                </Button>
              ))}
            </div>
          </div>
        </div>

        <div className="flex flex-col gap-2">
          <span className="px-1 text-xs font-medium text-muted-foreground">快捷操作</span>
          <div className="toolbar-panel-tools">
            <Button variant="outline" size="lg" onClick={() => onCommand({ c: 'window.arrange' })} disabled={busy}>
              <IconWindowApp className="size-4" />
              画布与练习并排
            </Button>
            {live && view.lesson.projecting && (
              <Button variant="destructive" size="lg" onClick={() => onCommand({ c: 'scene.clear' })} disabled={busy}>
                <IconStop className="size-4" />
                停止投屏
              </Button>
            )}
          </div>
        </div>

        {displays.length > 1 && (
          <div className="flex flex-col gap-2">
            <span className="px-1 text-xs font-medium text-muted-foreground">切换显示器</span>
            <div className="window-options" role="group" aria-label="控制条显示器">
              {displays.map((display) => (
                <Button
                  key={display.id}
                  variant={display.current ? 'default' : 'outline'}
                  aria-pressed={display.current}
                  onClick={() => onCommand({ c: 'window.move', displayId: display.id })}
                  disabled={busy}
                  className="truncate"
                >
                  {display.label}
                </Button>
              ))}
            </div>
          </div>
        )}
      </div>
    </Sheet>
  );
}
