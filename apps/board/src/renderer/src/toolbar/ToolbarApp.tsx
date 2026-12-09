import { useEffect, useRef, useState } from 'react';
import type { BoardCommand } from '../../../shared/commands';
import { run, toast, useBoardView } from '../api';
import { formatSeconds, useNow } from '../design/clock';
import { toolbarTask } from './task';
import { ToolbarTools, type ToolbarButton } from './ToolbarTools';
import { loadToolOrder, mergeToolOrder, TOOL_ORDER_KEY } from './tools';

export function ToolbarApp() {
  const view = useBoardView();
  const [busy, setBusy] = useState(false);
  const pending = useRef(false);
  const [tools, setTools] = useState(loadToolOrder);
  const now = useNow({ intervalMs: 500, snapshotTime: view?.now ?? 0 });
  const folded = view?.window?.toolbar.folded ?? false;
  const projectionError = view?.projection?.error;
  useEffect(() => {
    if (projectionError) toast(projectionError);
  }, [projectionError]);
  if (view === null) return null;
  const lesson = view.lesson;
  const live = lesson !== null && !lesson.ended;
  const pausedMs = view.timer?.pausedMs;
  const remainingMs = pausedMs ?? (view.timer?.endsAt ?? now) - now;
  const timerDetail =
    remainingMs > 0 ? `${pausedMs === undefined ? '' : '暂停 · '}${formatSeconds(remainingMs)}` : null;
  const task = toolbarTask(view);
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
  const panelOpen = view.window?.toolbar.panelOpen ?? false;
  const orientation = view.window?.toolbar.orientation ?? 'horizontal';
  const command = (value: BoardCommand) =>
    void perform(async () => {
      if (panelOpen && !(await run({ c: 'window.panel', open: false }))) return;
      await run(value);
    });
  const primary = () =>
    void perform(async () => {
      if (task === null) return;
      if (task.collect && !(await run({ c: 'items.close' }))) return;
      await run({ c: 'window.open', kind: task.target });
    });
  const foldedStatus = task?.collect ? task.detail : (timerDetail ?? (live && lesson.projecting ? '整屏投送中' : null));
  const visibleTools = tools.filter((tool) => tool.id !== 'task' || task !== null);
  const buttons: ToolbarButton[] = visibleTools.map((tool) => {
    const common = {
      tool,
      label: tool.label,
      actionDisabled: busy || (folded && tool.id !== 'fold'),
      description: tool.label,
    };
    switch (tool.id) {
      case 'task':
        return { ...common, label: task!.label, detail: task!.detail, primary: task!.primary, onClick: primary };
      case 'screen':
        return {
          ...common,
          label: live && lesson.projecting ? '停止投屏' : '投到平板',
          detail: live && lesson.projecting ? '整屏投送中' : null,
          primary: live && lesson.projecting,
          actionDisabled: busy || !live || folded,
          description: '将控制条所在屏幕投到学生平板',
          onClick: () => command({ c: live && lesson.projecting ? 'scene.clear' : 'screen.start' }),
        };
      case 'courseware':
        return {
          ...common,
          description: '收起所有教学窗口，控制条和课堂任务保留',
          actionDisabled:
            common.actionDisabled || !view.window?.windows.some((item) => item.kind !== 'toolbar' && item.visible),
          onClick: () => command({ c: 'window.return' }),
        };
      case 'more':
        return {
          ...common,
          expanded: panelOpen,
          onClick: (button) => {
            const trigger = button.getBoundingClientRect();
            const center =
              orientation === 'vertical'
                ? (trigger.y + trigger.height / 2) / window.innerHeight
                : (trigger.x + trigger.width / 2) / window.innerWidth;
            void perform(async () => {
              await run({ c: 'window.panel', open: !panelOpen, anchor: Math.max(0, Math.min(1, center)) });
            });
          },
        };
      case 'fold':
        return {
          ...common,
          label: folded ? '展开' : '折叠',
          expanded: !folded,
          detail: folded ? foldedStatus : null,
          onClick: () => command({ c: 'window.toolbar', folded: !folded }),
        };
      default: {
        const kind = tool.id;
        const state = view.window?.windows.find((item) => item.kind === kind);
        const active = view.window?.activeTool === kind && state?.visible;
        return {
          ...common,
          active: active ?? false,
          visible: state?.visible ?? false,
          detail: kind === 'timer' ? timerDetail : null,
          description: state?.visible
            ? active
              ? '再次点击收起当前窗口'
              : '点击将窗口带到前台'
            : state?.open
              ? '点击恢复窗口'
              : '点击打开窗口',
          onClick: () => command({ c: 'window.toggle', kind }),
        };
      }
    }
  });
  return (
    <div className={`toolbar-shell${folded ? ' toolbar-folded' : ''}`} data-orientation={orientation}>
      <nav className="toolbar" aria-label="课堂控制条">
        <span className="toolbar-drag" aria-hidden="true" />
        <ToolbarTools
          tools={visibleTools}
          buttons={buttons}
          folded={folded}
          orientation={orientation}
          onChange={(next) => {
            const order = mergeToolOrder(tools, next);
            setTools(order);
            try {
              localStorage.setItem(TOOL_ORDER_KEY, JSON.stringify(order.map((tool) => tool.id)));
            } catch {
              // The toolbar still reorders when storage is unavailable.
            }
          }}
        />
        <span className="toolbar-drag" aria-hidden="true" />
      </nav>
    </div>
  );
}
