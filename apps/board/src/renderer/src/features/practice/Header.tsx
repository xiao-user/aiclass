import { useState, type MouseEvent as ReactMouseEvent, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconArrowLeft, IconBeaker, IconChevronDown } from '@/design/icons';
import { WindowControls, WindowDragHint } from '@/design/WindowControls';
import { run, useBoardView } from '../../api';

export type Mode = 'question' | 'student' | 'group';

const ALL_TABS: { mode: Mode; label: string }[] = [
  { mode: 'question', label: '按题目查看' },
  { mode: 'student', label: '按学生查看' },
  { mode: 'group', label: '按小组查看' },
];

interface Props {
  title?: string;
  left?: ReactNode;
  center?: ReactNode;
  actions?: ReactNode;
  mode?: Mode;
  modes?: readonly Mode[];
  onMode?: (m: Mode) => void;
  showBack?: boolean;
  onTool: (action: 'back' | 'min' | 'close') => void;
  demo?: {
    canFinish: boolean;
    onFinish: () => void;
    onReset: () => void;
  };
}

export default function Header({ left, center, actions, mode, modes, onMode, showBack = true, onTool, demo }: Props) {
  const view = useBoardView();
  const [open, setOpen] = useState(false);
  const tabs = modes ? ALL_TABS.filter((t) => modes.includes(t.mode)) : ALL_TABS;

  const runAction = (fn: () => void) => {
    fn();
    setOpen(false);
  };

  const handleDoubleClick = (event: ReactMouseEvent<HTMLElement>) => {
    const target = event.target as HTMLElement | null;
    if (target?.closest('button, a, input, select, textarea, [role="button"], [role="tab"], [role="combobox"]')) {
      return;
    }
    void run({ c: 'window.mode', mode: view?.window?.mode === 'full' ? 'windowed' : 'full' });
  };

  return (
    <footer
      onDoubleClick={handleDoubleClick}
      className="window-footer window-footer-flush relative z-20 border-t border-border bg-slate-2/85 backdrop-blur-xl"
    >
      <div className="flex min-h-16 w-full flex-wrap items-center gap-2 px-5 py-2 md:flex-nowrap md:px-6">
        <div className="flex shrink-0 items-center gap-2">
          {showBack && (
            <Button
              type="button"
              variant="secondary"
              size="lg"
              onClick={() => onTool('back')}
              aria-label="返回"
              title="返回"
            >
              <IconArrowLeft className="size-4" />
              <span className="hidden xl:inline">返回</span>
            </Button>
          )}
          {left}
        </div>

        <WindowDragHint />

        <div className="flex shrink-0 flex-wrap items-center justify-center gap-2">
          {center ??
            (mode && (
              <ToggleGroup
                type="single"
                variant="outline"
                size="lg"
                aria-label="查看方式"
                value={mode}
                onValueChange={(next) => {
                  if (next === 'question' || next === 'student' || next === 'group') onMode?.(next);
                }}
              >
                {tabs.map((t) => (
                  <ToggleGroupItem key={t.mode} value={t.mode}>
                    {t.label}
                  </ToggleGroupItem>
                ))}
              </ToggleGroup>
            ))}
          {actions}
        </div>

        <div className="flex min-w-0 flex-1 items-center justify-end gap-2">
          {demo && (
            <Popover open={open} onOpenChange={setOpen}>
              <PopoverTrigger asChild>
                <Button type="button" variant="outline" size="lg">
                  <IconBeaker className="size-3.5" />
                  <span className="hidden sm:inline">模拟数据</span>
                  <IconChevronDown className={`size-3.5 transition ${open ? 'rotate-180' : ''}`} />
                </Button>
              </PopoverTrigger>
              <PopoverContent align="end" side="top" className="w-48 gap-0.5 p-1">
                <Button
                  type="button"
                  variant="ghost"
                  disabled={!demo.canFinish}
                  onClick={() => runAction(demo.onFinish)}
                  className="w-full justify-start"
                >
                  模拟 AI 批改完成
                </Button>
                <Button
                  type="button"
                  variant="ghost"
                  onClick={() => runAction(demo.onReset)}
                  className="w-full justify-start"
                >
                  重置 AI 批改
                </Button>
              </PopoverContent>
            </Popover>
          )}
          {view && <WindowControls view={view} />}
        </div>
      </div>
    </footer>
  );
}
