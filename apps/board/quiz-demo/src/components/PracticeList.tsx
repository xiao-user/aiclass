import { useEffect, useRef, useState } from "react";
import {
  BarChart3,
  CalendarClock,
  ChevronDown,
  Eye,
  FileText,
  ListChecks,
  Sparkles,
  MoreHorizontal,
  Play,
  RotateCcw,
  Trash2,
  X,
} from "lucide-react";
import { getQuestion, isAiQuestion } from "../data";
import { QuestionVisual } from "./QuestionVisual";
import {
  type Module,
  type Practice,
  type Session,
  aiProgress,
  moduleMeta,
  sessionLabel,
  statusMeta,
  statusOf,
} from "../practices";
import { Chip } from "./ui";

const covers: Record<string, { glyph: string; bg: string }> = {
  语文: { glyph: "文", bg: "linear-gradient(135deg, #2f6bff 0%, #1b3fae 100%)" },
  数学: { glyph: "数", bg: "linear-gradient(135deg, #17a2a0 0%, #0c5f74 100%)" },
  英语: { glyph: "En", bg: "linear-gradient(135deg, #7a6cf0 0%, #3f35a8 100%)" },
};

export interface Summary {
  accuracy: number;
  submitted: number;
}

export interface ListHandlers {
  onStart: (p: Practice) => void;
  onPick: (p: Practice) => void;
  onReport: (p: Practice) => void;
  onPreview: (p: Practice) => void;
  onClear: (p: Practice) => void;
  onRestart: (p: Practice) => void;
  onResume: () => void;
}

interface Props extends ListHandlers {
  practices: Practice[];
  session: Session | null;
  summaries: Record<string, Summary | undefined>;
}

export default function PracticeList({ practices, session, summaries, ...h }: Props) {
  return (
    <div className="mx-auto max-w-[1180px] px-5 pt-6 pb-16 md:px-8 md:pt-8">
      {practices.length ? (
        <ul className="space-y-3">
          {practices.map((p, i) => (
            <li key={p.id} className="animate-rise" style={{ animationDelay: `${i * 40}ms` }}>
              <PracticeCard p={p} session={session} summary={summaries[p.id]} {...h} />
            </li>
          ))}
        </ul>
      ) : (
        <div className="grid place-items-center rounded-[28px] border border-dashed border-line bg-white/60 py-20 text-center">
          <FileText className="size-8 text-faint" />
          <p className="mt-3 text-sm text-muted">没有符合筛选条件的练习</p>
        </div>
      )}
    </div>
  );
}

export function ListHero({
  module,
  onModule,
  counts,
  showSwitcher = true,
}: {
  module: Module;
  onModule: (m: Module) => void;
  counts: Record<Module, number>;
  showSwitcher?: boolean;
}) {
  return (
    <div className="mx-auto flex max-w-[1180px] flex-wrap items-end justify-between gap-6 px-5 pt-8 md:px-8 md:pt-12">
      <h1 className="font-serif text-[34px] leading-tight font-semibold md:text-[40px]">
        {moduleMeta[module].label}
      </h1>
      {showSwitcher && (
        <div
          role="tablist"
          aria-label="模块"
          className="flex rounded-full bg-white p-1 shadow-card ring-1 ring-line ring-inset"
        >
          {(Object.keys(moduleMeta) as Module[]).map((m) => {
            const sel = m === module;
            return (
              <button
                key={m}
                role="tab"
                aria-selected={sel}
                onClick={() => onModule(m)}
                className={`flex items-center gap-2 rounded-full px-5 py-2.5 text-[15px] font-medium transition ${
                  sel ? "bg-ink text-white" : "text-muted hover:text-ink"
                }`}
              >
                {moduleMeta[m].label}
                <span
                  className={`rounded-full px-1.5 text-xs tabular-nums ${sel ? "bg-white/15" : "bg-line-2"}`}
                >
                  {counts[m]}
                </span>
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}

export function SessionBanner({
  session,
  practice,
  total,
  onResume,
}: {
  session: Session;
  practice: Practice;
  total: number;
  onResume: () => void;
}) {
  const elapsed = useElapsed(session.startedAt);
  const done = Object.keys(session.submitted).length;
  const scope = sessionLabel(practice, session);
  return (
    <div className="mx-auto max-w-[1180px] px-5 pt-6 md:px-8">
      <div className="animate-rise flex flex-wrap items-center gap-x-5 gap-y-3 rounded-[22px] bg-ink px-5 py-4 text-white shadow-card md:px-6">
        <span className="relative flex size-2.5">
          <span className="absolute inset-0 animate-ping rounded-full bg-[#5ee0c4] opacity-70" />
          <span className="relative size-2.5 rounded-full bg-[#5ee0c4]" />
        </span>
        <div className="min-w-0 flex-1">
          <div className="truncate font-medium">
            正在作答 · {practice.title}
            <span className="ml-2 text-white/55">{scope}</span>
          </div>
          <div className="mt-0.5 text-xs text-white/55 tabular-nums">
            已提交 {done}/{total} 人 · 计时 {fmt(elapsed)}
          </div>
        </div>
        <button
          type="button"
          onClick={onResume}
          className="rounded-full bg-white px-5 py-2 text-sm font-semibold text-ink transition hover:bg-white/90"
        >
          返回作答
        </button>
      </div>
    </div>
  );
}

export function useElapsed(startedAt: number) {
  const [now, setNow] = useState(Date.now());
  useEffect(() => {
    const id = window.setInterval(() => setNow(Date.now()), 1000);
    return () => window.clearInterval(id);
  }, []);
  return Math.max(0, Math.floor((now - startedAt) / 1000));
}

const fmt = (s: number) =>
  `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;

function PracticeCard({
  p,
  session,
  summary,
  onStart,
  onPick,
  onReport,
  onPreview,
  onClear,
  onRestart,
  onResume,
}: { p: Practice; session: Session | null; summary?: Summary } & ListHandlers) {
  const cover = covers[p.subject] ?? covers["语文"];
  const status = statusOf(p, session);
  const meta = statusMeta[status];
  const interactive = p.module === "interactive";
  const live = status === "live";
  const hasData = p.answered.length > 0;
  const ai = aiProgress(p, isAiQuestion);
  const [menu, setMenu] = useState(false);
  const menuRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!menu) return;
    const close = (e: PointerEvent) =>
      !menuRef.current?.contains(e.target as Node) && setMenu(false);
    document.addEventListener("pointerdown", close);
    return () => document.removeEventListener("pointerdown", close);
  }, [menu]);

  const item = (fn: () => void) => () => {
    setMenu(false);
    fn();
  };

  return (
    <article
      className={`relative flex flex-wrap items-center gap-5 rounded-[24px] border bg-white p-4 pr-5 shadow-card transition md:flex-nowrap md:gap-6 md:p-5 md:pr-6 ${
        live ? "border-accent/40 ring-4 ring-accent/10" : "border-line"
      } ${menu ? "z-20" : ""}`}
    >
      <div
        aria-hidden="true"
        className="relative grid h-[88px] w-[120px] shrink-0 place-items-center overflow-hidden rounded-2xl text-white"
        style={{ background: cover.bg }}
      >
        <span
          className="absolute inset-0 opacity-20"
          style={{
            backgroundImage: "radial-gradient(circle at 1px 1px, #fff 1px, transparent 0)",
            backgroundSize: "12px 12px",
          }}
        />
        <span className="absolute -right-6 -bottom-8 size-24 rounded-full bg-white/15" />
        <span className="relative font-serif text-[34px] font-semibold">{cover.glyph}</span>
      </div>

      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-2.5">
          <h2 className="truncate text-[19px] font-semibold">{p.title}</h2>
          <span
            className={`flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ${meta.tone}`}
          >
            {live && <span className="size-1.5 animate-pulse rounded-full bg-white" />}
            {meta.label}
          </span>
          <AiChip state={ai.state} done={ai.done} total={ai.total} />
        </div>
        <div className="mt-2.5 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-sm text-muted">
          <Chip>{p.subject}</Chip>
          <span>{p.questionIds.length} 道题</span>
          <span className="flex items-center gap-1.5 tabular-nums">
            <CalendarClock className="size-3.5" />
            {p.time}
          </span>
          {summary && (
            <span className="flex items-center gap-3 text-ink-2">
              <span className="h-3 w-px bg-line" />
              正确率 <b className="font-semibold text-ink">{summary.accuracy}%</b>
              <span className="text-muted">提交 {summary.submitted} 人</span>
            </span>
          )}
        </div>
        {interactive && (
          <div className="mt-3 flex items-center gap-3">
            <div
              className="flex gap-1"
              aria-label={`已答 ${p.answered.length} / ${p.questionIds.length} 题`}
            >
              {p.questionIds.map((id) => {
                const isLive = session?.practiceId === p.id && session.questionIds.includes(id);
                return (
                  <i
                    key={id}
                    className={`block h-1.5 w-6 rounded-full ${isLive ? "animate-pulse bg-accent" : p.answered.includes(id) ? "bg-correct" : "bg-line"}`}
                  />
                );
              })}
            </div>
            <span className="text-xs text-muted tabular-nums">
              已答 {p.answered.length}/{p.questionIds.length}
            </span>
          </div>
        )}
      </div>

      <div className="flex w-full items-center justify-end gap-2 md:w-auto">
        <>
          {interactive && (
            <ActionButton
              variant="outline"
              onClick={() => onPick(p)}
              icon={<ListChecks className="size-4" />}
            >
              选题练习
            </ActionButton>
          )}
          {live ? (
            <ActionButton
              variant="accent"
              onClick={onResume}
              icon={<Play className="size-3.5 fill-current" />}
            >
              返回作答
            </ActionButton>
          ) : hasData ? (
            <ActionButton
              variant="ink"
              onClick={() => onReport(p)}
              icon={<BarChart3 className="size-4" />}
            >
              查看报告
            </ActionButton>
          ) : (
            <ActionButton
              variant="accent"
              onClick={() => onStart(p)}
              icon={<Play className="size-3.5 fill-current" />}
            >
              开始练习
            </ActionButton>
          )}
          <div ref={menuRef} className="relative">
            <button
              type="button"
              aria-label="更多操作"
              aria-haspopup="menu"
              aria-expanded={menu}
              onClick={() => setMenu((v) => !v)}
              className="grid size-10 place-items-center rounded-full text-ink-2 transition hover:bg-line-2"
            >
              <MoreHorizontal className="size-5" />
            </button>
            {menu && (
              <div
                role="menu"
                className="animate-rise absolute top-full right-0 mt-2 w-52 rounded-2xl border border-line bg-white p-1.5 shadow-pop"
              >
                <MenuItem icon={<Eye className="size-4" />} onClick={item(() => onPreview(p))}>
                  预览题目
                </MenuItem>
                {hasData && (
                  <MenuItem
                    icon={<RotateCcw className="size-4" />}
                    disabled={live}
                    onClick={item(() => onRestart(p))}
                  >
                    清空并重新练习
                  </MenuItem>
                )}
                {hasData && (
                  <MenuItem
                    icon={<Trash2 className="size-4" />}
                    danger
                    disabled={live}
                    onClick={item(() => onClear(p))}
                  >
                    清除作答数据
                  </MenuItem>
                )}
                {live && (
                  <p className="px-3 pt-1 pb-1.5 text-xs text-muted">
                    作答进行中，结束后才能清除数据
                  </p>
                )}
              </div>
            )}
          </div>
        </>
      </div>
    </article>
  );
}

export function AiChip({
  state,
  done,
  total,
  idle,
}: {
  state: "none" | "grading" | "done";
  done: number;
  total: number;
  /** Question is AI-graded but has no answers yet. */
  idle?: boolean;
}) {
  if (state === "none" && !idle) return null;
  const grading = state === "grading";
  return (
    <span
      className={`flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ${
        grading ? "bg-pending-soft text-pending" : "bg-line-2 text-ink-2"
      }`}
    >
      <Sparkles className={`size-3 ${grading ? "animate-pulse" : "text-pending"}`} />
      {idle ? "AI 批改" : grading ? `AI 批改中${total ? ` ${done}/${total}` : ""}` : "AI 已批改"}
    </span>
  );
}

export function ActionButton({
  children,
  icon,
  onClick,
  variant,
  disabled,
}: {
  children: React.ReactNode;
  icon?: React.ReactNode;
  onClick: () => void;
  variant: "accent" | "ink" | "outline" | "ghost" | "danger";
  disabled?: boolean;
}) {
  const styles = {
    accent:
      "bg-accent text-white shadow-[0_6px_16px_-6px_rgb(47_107_255/0.7)] hover:brightness-110",
    ink: "bg-ink text-white hover:bg-ink-2",
    outline: "border border-line bg-white text-ink-2 hover:border-faint hover:text-ink",
    ghost: "text-ink-2 hover:bg-line-2 hover:text-ink",
    danger: "text-wrong hover:bg-wrong-soft",
  };
  return (
    <button
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={`flex items-center gap-1.5 rounded-full py-2 pr-5 pl-4 text-sm font-medium whitespace-nowrap transition disabled:pointer-events-none disabled:opacity-40 ${styles[variant]}`}
    >
      {icon}
      {children}
    </button>
  );
}

function MenuItem({
  children,
  icon,
  onClick,
  danger,
  disabled,
}: {
  children: React.ReactNode;
  icon: React.ReactNode;
  onClick: () => void;
  danger?: boolean;
  disabled?: boolean;
}) {
  return (
    <button
      role="menuitem"
      type="button"
      disabled={disabled}
      onClick={onClick}
      className={`flex w-full items-center gap-2.5 rounded-xl px-3 py-2.5 text-left text-sm transition disabled:pointer-events-none disabled:opacity-40 ${
        danger ? "text-wrong hover:bg-wrong-soft" : "text-ink-2 hover:bg-line-2"
      }`}
    >
      {icon}
      {children}
    </button>
  );
}

export function FilterSelect({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: string;
  options: { value: string; label: string }[];
  onChange: (v: string) => void;
}) {
  return (
    <label className="flex items-center gap-2 text-sm text-muted">
      <span className="hidden sm:inline">{label}</span>
      <span className="relative">
        <select
          value={value}
          onChange={(e) => onChange(e.target.value)}
          aria-label={label}
          className="appearance-none rounded-full border border-line bg-white py-1.5 pr-9 pl-4 text-sm font-medium text-ink shadow-[0_1px_2px_rgb(15_27_51/0.04)] transition outline-none hover:border-faint focus-visible:ring-2 focus-visible:ring-accent/40"
        >
          {options.map((o) => (
            <option key={o.value} value={o.value}>
              {o.label}
            </option>
          ))}
        </select>
        <ChevronDown className="pointer-events-none absolute top-1/2 right-3 size-4 -translate-y-1/2 text-muted" />
      </span>
    </label>
  );
}

export function PreviewDialog({
  practice,
  onClose,
}: {
  practice: Practice | null;
  onClose: () => void;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (practice && !d.open) d.showModal();
    else if (!practice && d.open) d.close();
  }, [practice]);
  const list = practice ? practice.questionIds.map((id) => getQuestion(id)) : [];

  return (
    <dialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="preview-title"
      className="m-auto h-[min(720px,92dvh)] w-[min(760px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-white p-0 text-ink shadow-pop open:flex open:flex-col"
    >
      {practice && (
        <>
          <header className="flex items-center justify-between gap-4 border-b border-line-2 px-6 py-5 md:px-8">
            <div>
              <div className="text-xs text-muted">试卷预览 · {list.length} 道题</div>
              <h2 id="preview-title" className="mt-1 font-serif text-xl font-semibold">
                {practice.title}
              </h2>
            </div>
            <form method="dialog">
              <button
                type="submit"
                aria-label="关闭预览"
                autoFocus
                className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
              >
                <X className="size-4" />
              </button>
            </form>
          </header>
          <ol className="scrollbar-thin overscroll-contain min-h-0 flex-1 space-y-3 overflow-y-auto px-6 py-6 md:px-8">
            {list.map((q, i) => (
              <li key={i} className="flex gap-4 rounded-2xl border border-line-2 p-4">
                <span className="font-serif text-xl leading-none font-semibold text-faint">
                  {String(i + 1).padStart(2, "0")}
                </span>
                <div className="min-w-0">
                  <Chip>{q.type}</Chip>
                  <div className="mt-2 text-[15px] leading-7 text-ink-2">
                    {q.custom ? <QuestionVisual q={q} variant="thumb" /> : q.stem}
                  </div>
                </div>
              </li>
            ))}
          </ol>
        </>
      )}
    </dialog>
  );
}
