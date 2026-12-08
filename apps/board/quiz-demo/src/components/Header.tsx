import { useEffect, useRef, useState, type ReactNode } from "react";
import { ArrowLeft, Beaker, ChevronDown, Minus, X } from "lucide-react";

export type Mode = "question" | "student" | "group";

const tabs: { mode: Mode; label: string }[] = [
  { mode: "question", label: "按题目查看" },
  { mode: "student", label: "按学生查看" },
  { mode: "group", label: "按小组查看" },
];

interface Props {
  title: string;
  /** Replaces the view tabs in the middle slot. */
  center?: ReactNode;
  /** Rendered before the window tools, e.g. a primary page action. */
  actions?: ReactNode;
  mode?: Mode;
  onMode?: (m: Mode) => void;
  showBack?: boolean;
  onTool: (action: "back" | "min" | "close") => void;
  demo?: {
    canFinish: boolean;
    onFinish: () => void;
    onReset: () => void;
  };
}

export default function Header({
  title,
  center,
  actions,
  mode,
  onMode,
  showBack = true,
  onTool,
  demo,
}: Props) {
  const [open, setOpen] = useState(false);
  const menuRef = useRef<HTMLDivElement>(null);
  const tabRefs = useRef<(HTMLButtonElement | null)[]>([]);

  useEffect(() => {
    if (!open) return;
    const close = (e: MouseEvent) => !menuRef.current?.contains(e.target as Node) && setOpen(false);
    const esc = (e: KeyboardEvent) => e.key === "Escape" && setOpen(false);
    document.addEventListener("mousedown", close);
    document.addEventListener("keydown", esc);
    return () => {
      document.removeEventListener("mousedown", close);
      document.removeEventListener("keydown", esc);
    };
  }, [open]);

  const onTabKey = (e: React.KeyboardEvent, i: number) => {
    if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(e.key)) return;
    e.preventDefault();
    const j =
      e.key === "Home"
        ? 0
        : e.key === "End"
          ? tabs.length - 1
          : (i + (e.key === "ArrowRight" ? 1 : -1) + tabs.length) % tabs.length;
    tabRefs.current[j]?.focus();
    onMode?.(tabs[j].mode);
  };

  const run = (fn: () => void) => {
    fn();
    setOpen(false);
  };

  return (
    <header className="relative z-20 border-t border-line bg-paper/85 backdrop-blur-xl">
      <div className="mx-auto grid min-h-16 py-3 md:py-0 max-w-[1480px] grid-cols-[1fr_auto] items-center gap-4 px-5 md:grid-cols-[1fr_auto_1fr] md:px-8">
        <div className="flex min-w-0 items-center gap-3">
          <span className="grid size-9 place-items-center rounded-xl bg-ink font-serif text-[15px] font-semibold text-white shadow-sm">
            学
          </span>
          <div className="min-w-0 leading-tight">
            <div className="text-[11px] font-medium tracking-[0.18em] text-muted">AI 学堂</div>
            <div className="truncate font-serif text-[17px] font-semibold">{title}</div>
          </div>
        </div>

        <div className="order-last col-span-2 -mx-1 flex min-w-0 justify-center md:order-none md:col-span-1 md:mx-0">
          {center ??
            (mode && (
              <div role="tablist" aria-label="查看方式">
                <div className="flex rounded-full bg-line-2 p-1 ring-1 ring-line ring-inset">
                  {tabs.map((t, i) => {
                    const sel = t.mode === mode;
                    return (
                      <button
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
                          sel
                            ? "bg-white text-ink shadow-[0_1px_3px_rgb(0_0_0/0.1)]"
                            : "text-muted hover:text-ink"
                        }`}
                      >
                        {t.label}
                      </button>
                    );
                  })}
                </div>
              </div>
            ))}
        </div>

        <div className="flex items-center justify-end gap-1">
          {actions}
          {demo && (
            <div ref={menuRef} className="relative mr-1">
              <button
                type="button"
                aria-expanded={open}
                aria-haspopup="menu"
                onClick={() => setOpen((v) => !v)}
                className="flex items-center gap-1.5 rounded-full border border-dashed border-faint/70 px-3 py-1.5 text-xs font-medium text-muted transition hover:border-ink-2 hover:text-ink"
              >
                <Beaker className="size-3.5" />
                <span className="hidden sm:inline">模拟数据</span>
                <ChevronDown className={`size-3.5 transition ${open ? "rotate-180" : ""}`} />
              </button>
              {open && (
                <div
                  role="menu"
                  className="animate-rise absolute right-0 bottom-full mb-2 w-48 overflow-hidden rounded-2xl border border-line bg-white p-1.5 shadow-pop"
                >
                  <MenuItem onClick={() => run(demo.onFinish)} disabled={!demo.canFinish}>
                    模拟 AI 批改完成
                  </MenuItem>
                  <MenuItem onClick={() => run(demo.onReset)}>重置 AI 批改</MenuItem>
                </div>
              )}
            </div>
          )}
          {showBack && (
            <ToolButton label="返回" onClick={() => onTool("back")}>
              <ArrowLeft className="size-4" />
            </ToolButton>
          )}
          <ToolButton label="最小化" onClick={() => onTool("min")}>
            <Minus className="size-4" />
          </ToolButton>
          <ToolButton label="关闭" danger onClick={() => onTool("close")}>
            <X className="size-4" />
          </ToolButton>
        </div>
      </div>
    </header>
  );
}

function MenuItem({
  children,
  onClick,
  disabled,
}: {
  children: React.ReactNode;
  onClick: () => void;
  disabled?: boolean;
}) {
  return (
    <button
      role="menuitem"
      type="button"
      disabled={disabled}
      onClick={onClick}
      className="block w-full rounded-xl px-3 py-2 text-left text-sm text-ink-2 transition hover:bg-line-2 disabled:pointer-events-none disabled:text-faint"
    >
      {children}
    </button>
  );
}

function ToolButton({
  label,
  children,
  onClick,
  danger,
}: {
  label: string;
  children: React.ReactNode;
  onClick: () => void;
  danger?: boolean;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-label={label}
      title={label}
      className={`group flex h-9 items-center gap-1.5 rounded-full px-2.5 text-sm text-ink-2 transition xl:px-3 ${
        danger ? "hover:bg-wrong-soft hover:text-wrong" : "hover:bg-line-2 hover:text-ink"
      }`}
    >
      {children}
      <span className="hidden xl:inline">{label}</span>
    </button>
  );
}
