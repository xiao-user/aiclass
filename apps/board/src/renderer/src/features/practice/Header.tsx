import { useEffect, useRef, useState, type KeyboardEvent as ReactKeyboardEvent, type ReactNode } from 'react';
import { RawButton } from '@/components/ui/primitives';
import { IconArrowLeft, IconBeaker, IconChevronDown, IconClose, IconMinusMedium } from '@/design/icons';

export type Mode = 'question' | 'student' | 'group';

const ALL_TABS: { mode: Mode; label: string }[] = [
  { mode: 'question', label: '按题目查看' },
  { mode: 'student', label: '按学生查看' },
  { mode: 'group', label: '按小组查看' },
];

interface Props {
  title: string;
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

export default function Header({ title, center, actions, mode, modes, onMode, showBack = true, onTool, demo }: Props) {
  const [open, setOpen] = useState(false);
  const menuRef = useRef<HTMLDivElement>(null);
  const tabRefs = useRef<(HTMLButtonElement | null)[]>([]);
  const tabs = modes ? ALL_TABS.filter((t) => modes.includes(t.mode)) : ALL_TABS;

  useEffect(() => {
    if (!open) return;
    const close = (e: MouseEvent) => !menuRef.current?.contains(e.target as Node) && setOpen(false);
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && setOpen(false);
    document.addEventListener('mousedown', close);
    document.addEventListener('keydown', esc);
    return () => {
      document.removeEventListener('mousedown', close);
      document.removeEventListener('keydown', esc);
    };
  }, [open]);

  const onTabKey = (e: ReactKeyboardEvent, i: number) => {
    if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(e.key)) return;
    e.preventDefault();
    const j =
      e.key === 'Home'
        ? 0
        : e.key === 'End'
          ? tabs.length - 1
          : (i + (e.key === 'ArrowRight' ? 1 : -1) + tabs.length) % tabs.length;
    tabRefs.current[j]?.focus();
    const target = tabs[j];
    if (target) onMode?.(target.mode);
  };

  const runAction = (fn: () => void) => {
    fn();
    setOpen(false);
  };

  return (
    <header className="relative z-20 border-t border-line bg-paper/85 backdrop-blur-xl">
      <div className="mx-auto flex min-h-16 max-w-[1480px] flex-wrap items-center justify-between gap-x-4 gap-y-2 px-5 py-2.5 md:flex-nowrap md:px-8 md:py-0">
        <div className="flex shrink-0 items-center gap-3">
          <span className="grid size-9 place-items-center rounded-xl bg-hero font-serif text-[15px] font-semibold text-hero-fg shadow-sm">
            学
          </span>
          <div className="min-w-0 leading-tight">
            <div className="text-[11px] font-medium tracking-[0.18em] text-muted-foreground">AI 学堂</div>
            <div className="truncate font-serif text-[17px] font-semibold">{title}</div>
          </div>
        </div>

        <div className="order-last flex w-full min-w-0 justify-center md:order-none md:w-auto md:flex-1">
          {center ??
            (mode && (
              <div role="tablist" aria-label="查看方式">
                <div className="flex rounded-full bg-line-2 p-1 ring-1 ring-line ring-inset">
                  {tabs.map((t, i) => {
                    const sel = t.mode === mode;
                    return (
                      <RawButton
                        key={t.mode}
                        ref={(el) => {
                          tabRefs.current[i] = el;
                        }}
                        role="tab"
                        aria-selected={sel}
                        aria-controls={`view-${t.mode}`}
                        tabIndex={sel ? 0 : -1}
                        onKeyDown={(e) => onTabKey(e, i)}
                        onClick={() => onMode?.(t.mode)}
                        className={`rounded-full px-4 py-1.5 text-sm font-medium whitespace-nowrap transition-all md:px-5 ${
                          sel ? 'bg-surface text-ink shadow-sm' : 'text-muted-foreground hover:text-ink'
                        }`}
                      >
                        {t.label}
                      </RawButton>
                    );
                  })}
                </div>
              </div>
            ))}
        </div>

        <div className="flex shrink-0 items-center justify-end gap-1.5">
          {actions}
          {demo && (
            <div ref={menuRef} className="relative mr-1 shrink-0">
              <RawButton
                type="button"
                aria-expanded={open}
                aria-haspopup="menu"
                onClick={() => setOpen((v) => !v)}
                className="flex items-center gap-1.5 rounded-full border border-dashed border-faint/70 px-3 py-1.5 text-xs font-medium whitespace-nowrap text-muted-foreground transition hover:border-ink-2 hover:text-ink"
              >
                <IconBeaker className="size-3.5" />
                <span className="hidden sm:inline">模拟数据</span>
                <IconChevronDown className={`size-3.5 transition ${open ? 'rotate-180' : ''}`} />
              </RawButton>
              {open && (
                <div
                  role="menu"
                  className="animate-rise absolute right-0 bottom-full mb-2 w-48 overflow-hidden rounded-2xl border border-line bg-surface p-1.5 shadow-pop"
                >
                  <MenuItem onClick={() => runAction(demo.onFinish)} disabled={!demo.canFinish}>
                    模拟 AI 批改完成
                  </MenuItem>
                  <MenuItem onClick={() => runAction(demo.onReset)}>重置 AI 批改</MenuItem>
                </div>
              )}
            </div>
          )}
          {showBack && (
            <ToolButton label="返回" onClick={() => onTool('back')}>
              <IconArrowLeft className="size-4" />
            </ToolButton>
          )}
          <ToolButton label="最小化" onClick={() => onTool('min')}>
            <IconMinusMedium className="size-4" />
          </ToolButton>
          <ToolButton label="关闭" danger onClick={() => onTool('close')}>
            <IconClose className="size-4" />
          </ToolButton>
        </div>
      </div>
    </header>
  );
}

function MenuItem({ children, onClick, disabled }: { children: ReactNode; onClick: () => void; disabled?: boolean }) {
  return (
    <RawButton
      role="menuitem"
      type="button"
      disabled={disabled}
      onClick={onClick}
      className="block w-full rounded-xl px-3 py-2 text-left text-sm text-ink-2 transition hover:bg-line-2 disabled:pointer-events-none disabled:text-faint"
    >
      {children}
    </RawButton>
  );
}

function ToolButton({
  label,
  children,
  onClick,
  danger,
}: {
  label: string;
  children: ReactNode;
  onClick: () => void;
  danger?: boolean;
}) {
  return (
    <RawButton
      type="button"
      onClick={onClick}
      aria-label={label}
      title={label}
      className={`group flex h-9 shrink-0 items-center gap-1.5 rounded-full px-2.5 text-sm whitespace-nowrap text-ink-2 transition xl:px-3 ${
        danger ? 'hover:bg-wrong-soft hover:text-wrong' : 'hover:bg-line-2 hover:text-ink'
      }`}
    >
      {children}
      <span className="hidden xl:inline">{label}</span>
    </RawButton>
  );
}
