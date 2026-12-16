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
  onInlineCommand,
  onEnd,
  bodyRef,
}: {
  readonly view: BoardView;
  readonly panel: ToolbarPanelKind;
  readonly busy: boolean;
  readonly onClose: () => void;
  readonly onPanel: (panel: ToolbarPanelKind) => void;
  readonly onCommand: (command: BoardCommand) => void;
  readonly onInlineCommand: (command: BoardCommand) => void;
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
  const appVersion = view.appVersion ? `v${view.appVersion}` : '本地构建';
  const update = view.update;
  const updateSupported = update?.supported === true;
  const updateSubtitle = !updateSupported
    ? '当前环境手动更新'
    : update.status === 'checking'
      ? '正在检查更新…'
      : update.status === 'downloading'
        ? `正在下载${update.version ? ` v${update.version}` : ''} (${update.progress ?? 0}%)`
        : update.status === 'downloaded'
          ? live
            ? `${update.version ? `v${update.version} ` : '新版本'}下课退出后生效`
            : `新版${update.version ? ` v${update.version}` : ''}已就绪`
          : update.status === 'error'
            ? (update.message ?? '暂无法连接更新服务')
            : update.status === 'latest'
              ? '已是最新版本'
              : '支持在线静默更新';
  const conn = view.classroomConnection;
  const connLabel =
    conn === 'connected'
      ? '已连接'
      : conn === 'connecting'
        ? '连接中…'
        : conn === 'offline'
          ? '离线重连中'
          : conn === 'unauthorized'
            ? '登录已过期'
            : '本地模式';
  const connDotClass =
    conn === 'connected'
      ? 'bg-green-11'
      : conn === 'connecting' || conn === 'offline'
        ? 'bg-amber-11'
        : conn === 'unauthorized'
          ? 'bg-red-11'
          : 'bg-slate-10';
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
        <div className="divide-y divide-border/70 overflow-hidden rounded-xl border border-border/80 bg-slate-2/70">
          <ThemeControl inline />
          <div className="flex items-center justify-between gap-3 px-3.5 py-2.5">
            <span id="toolbar-orientation-label" className="text-sm font-medium text-foreground">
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
            <span className="text-sm font-medium text-foreground">停靠位置</span>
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

        <div className="flex flex-col gap-2">
          <span className="px-1 text-xs font-medium text-muted-foreground">系统与诊断</span>
          <div className="divide-y divide-border/70 overflow-hidden rounded-xl border border-border/80 bg-slate-2/70">
            <div className="flex items-center justify-between gap-3 px-3.5 py-2.5">
              <div className="min-w-0">
                <div className="flex items-center gap-2">
                  <span className="text-sm font-medium text-foreground">软件版本</span>
                  <span className="text-xs font-medium text-muted-foreground tabular-nums">{appVersion}</span>
                </div>
                <div className="truncate text-xs text-muted-foreground">{updateSubtitle}</div>
              </div>
              {updateSupported &&
                (update.status === 'downloaded' ? (
                  <Button
                    variant={live ? 'outline' : 'default'}
                    disabled={busy || live}
                    onClick={() => onInlineCommand({ c: 'app.update.install' })}
                  >
                    {live ? '上课中暂不重启' : '重启并更新'}
                  </Button>
                ) : (
                  <Button
                    variant="outline"
                    disabled={busy || update.status === 'checking' || update.status === 'downloading'}
                    onClick={() => onInlineCommand({ c: 'app.update.check' })}
                  >
                    {update.status === 'checking'
                      ? '检查中…'
                      : update.status === 'downloading'
                        ? `下载中 ${update.progress ?? 0}%`
                        : update.status === 'error'
                          ? '重试检查'
                          : '检查更新'}
                  </Button>
                ))}
            </div>
            <div className="flex items-center justify-between gap-3 px-3.5 py-2.5">
              <div className="flex min-w-0 items-center gap-2">
                <span className="text-sm font-medium text-foreground">云端服务</span>
                <span className="inline-flex items-center gap-1.5 text-xs text-muted-foreground">
                  <span className={`size-2 rounded-full ${connDotClass}`} aria-hidden="true" />
                  {connLabel}
                </span>
              </div>
              <div className="flex items-center gap-1.5">
                <Button variant="outline" disabled={busy} onClick={() => onCommand({ c: 'app.logs.open' })}>
                  打开日志
                </Button>
                <Button
                  variant="outline"
                  disabled={busy || live}
                  onClick={() => onCommand({ c: 'app.account.switch' })}
                >
                  切换账号
                </Button>
              </div>
            </div>
          </div>
        </div>
      </div>
    </Sheet>
  );
}
