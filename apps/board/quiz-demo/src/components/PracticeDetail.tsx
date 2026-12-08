import { useMemo, useState } from "react";
import {
  BarChart3,
  Check,
  ChevronRight,
  Play,
  RotateCcw,
  Sparkles,
  Trash2,
  X,
} from "lucide-react";
import { getQuestion, isAiQuestion } from "../data";
import { type Practice, type Session, rangeLabel } from "../practices";
import { ActionButton, AiChip } from "./PracticeList";
import { Chip } from "./ui";
import { QuestionVisual } from "./QuestionVisual";
import { rateColor } from "./QuestionsView";

export interface QuestionResult {
  rate: number | null;
  submitted: number;
  pending: number;
}

interface Props {
  practice: Practice;
  session: Session | null;
  results: Record<number, QuestionResult>;
  /** Start the given questions (practice order). Handles answered ones and conflicts upstream. */
  onStart: (ids: number[]) => void;
  onClear: (ids: number[]) => void;
  onRestart: (ids: number[]) => void;
  onViewQuestion: (id: number) => void;
  onReport: () => void;
  onClearAll: () => void;
  onResume: () => void;
  onRemoveQuestion: (id: number) => void;
}

const difficultyTone: Record<string, string> = {
  容易: "text-correct",
  中等: "text-partial",
  较难: "text-wrong",
};

export default function PracticeDetail({ practice: p, session, results, ...h }: Props) {
  const liveHere = session?.practiceId === p.id;
  const liveIds = liveHere ? session!.questionIds : [];
  const total = p.questionIds.length;
  const done = p.answered.length;
  const remaining = p.questionIds.filter((id) => !p.answered.includes(id) && !liveIds.includes(id));
  const [picked, setPicked] = useState<number[]>([]);

  const selectable = p.questionIds.filter((id) => !liveIds.includes(id));
  // Keep selection in practice order and drop anything that became live.
  const selected = useMemo(
    () => p.questionIds.filter((id) => picked.includes(id) && !liveIds.includes(id)),
    [p, picked, liveIds],
  );
  const selectedAnswered = selected.filter((id) => p.answered.includes(id));
  const nos = (ids: number[]) => ids.map((id) => p.questionIds.indexOf(id) + 1);

  const toggle = (id: number) =>
    setPicked((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  const allSelected = selected.length === selectable.length && selectable.length > 0;

  return (
    <div className="mx-auto max-w-[1180px] space-y-6 px-5 pt-8 pb-28 md:px-8 md:pt-12">
      <section className="flex flex-wrap items-end justify-between gap-6">
        <div>
          <h1 className="font-serif text-[32px] leading-tight font-semibold md:text-[36px]">
            {p.title}
          </h1>
          <div className="mt-3 flex items-center gap-4">
            <div className="flex gap-1">
              {p.questionIds.map((id) => (
                <i
                  key={id}
                  className={`block h-1.5 w-7 rounded-full ${
                    liveIds.includes(id)
                      ? "animate-pulse bg-accent"
                      : p.answered.includes(id)
                        ? "bg-correct"
                        : "bg-line"
                  }`}
                />
              ))}
            </div>
            <span className="text-sm text-muted tabular-nums">
              已答 <b className="font-semibold text-ink">{done}</b> / {total} 题
            </span>
          </div>
        </div>
        <div className="flex flex-wrap gap-2">
          {done > 0 && (
            <ActionButton
              variant="danger"
              disabled={liveHere}
              onClick={h.onClearAll}
              icon={<Trash2 className="size-4" />}
            >
              清除全部数据
            </ActionButton>
          )}
          {done > 0 && (
            <ActionButton
              variant="ink"
              onClick={h.onReport}
              icon={<BarChart3 className="size-4" />}
            >
              查看报告
            </ActionButton>
          )}
          {done === 0 && !liveHere && total > 0 && (
            <ActionButton
              variant="accent"
              onClick={() => h.onStart(p.questionIds)}
              icon={<Play className="size-3.5 fill-current" />}
            >
              整份开始练习
            </ActionButton>
          )}
          {done > 0 && remaining.length > 0 && (
            <ActionButton
              variant="accent"
              onClick={() => h.onStart(remaining)}
              icon={<Play className="size-3.5 fill-current" />}
            >
              作答剩余 {remaining.length} 题
            </ActionButton>
          )}
        </div>
      </section>

      <div className="flex flex-wrap items-center gap-2">
        <Pill
          onClick={() => setPicked(allSelected ? [] : selectable)}
          disabled={!selectable.length}
        >
          {allSelected ? "取消全选" : "全选"}
        </Pill>
        {remaining.length > 0 && done > 0 && (
          <Pill onClick={() => setPicked(remaining)}>选未答 {remaining.length}</Pill>
        )}
        {done > 0 && (
          <Pill onClick={() => setPicked(p.answered.filter((id) => !liveIds.includes(id)))}>
            选已答 {p.answered.length}
          </Pill>
        )}
      </div>

      {total === 0 && (
        <div className="rounded-[28px] border border-dashed border-line bg-white/60 py-20 text-center text-sm text-muted">
          暂无题目
        </div>
      )}

      <ol className="space-y-3">
        {p.questionIds.map((id, k) => {
          const q = getQuestion(id);
          const r = results[id];
          const answered = p.answered.includes(id);
          const isLive = liveIds.includes(id);
          const isSel = selected.includes(id);
          return (
            <li
              key={id}
              className={`animate-rise flex flex-wrap items-center gap-x-5 gap-y-4 rounded-[24px] border bg-white p-4 shadow-card transition md:flex-nowrap md:py-5 md:pr-7 md:pl-3 ${
                isLive
                  ? "border-accent/40 ring-4 ring-accent/10"
                  : isSel
                    ? "border-accent ring-4 ring-accent/15"
                    : "border-line"
              }`}
              style={{ animationDelay: `${k * 30}ms` }}
            >
              <button
                type="button"
                disabled={isLive}
                onClick={() => toggle(id)}
                aria-pressed={isSel}
                aria-label={`${isSel ? "取消选择" : "选择"}第 ${k + 1} 题`}
                className="group flex min-w-0 flex-1 items-center gap-4 rounded-2xl p-1 text-left disabled:cursor-default"
              >
                <span className="grid size-11 shrink-0 place-items-center">
                  <span
                    className={`grid size-6 place-items-center rounded-lg border-2 transition ${
                      isSel
                        ? "border-accent bg-accent text-white"
                        : isLive
                          ? "border-line bg-line-2"
                          : "border-faint/70 group-hover:border-accent"
                    }`}
                  >
                    {isSel && <Check className="size-4" strokeWidth={3.5} />}
                  </span>
                </span>
                <span className="font-serif text-[34px] leading-none font-semibold text-ink">
                  {String(k + 1).padStart(2, "0")}
                </span>
                <span className="min-w-0 flex-1">
                  <span className="flex flex-wrap items-center gap-2 text-xs text-muted">
                    <Chip>{q.type}</Chip>
                    {q.difficulty && (
                      <span>
                        难度{" "}
                        <b className={`font-semibold ${difficultyTone[q.difficulty] ?? ""}`}>
                          {q.difficulty}
                        </b>
                      </span>
                    )}
                    {q.custom && (
                      <span className="rounded-full bg-accent-soft px-2 py-0.5 font-medium text-accent">
                        课堂加题
                      </span>
                    )}
                    {isAiQuestion(id) && (
                      <AiChip
                        state={!answered ? "none" : p.graded.includes(id) ? "done" : "grading"}
                        done={0}
                        total={0}
                        idle={!answered && !isLive}
                      />
                    )}
                  </span>
                  <span
                    className="mt-2 line-clamp-2 block text-[15px] leading-7 text-ink-2"
                    title={q.stem}
                  >
                    {q.custom ? <QuestionVisual q={q} variant="thumb" /> : q.stem}
                  </span>
                </span>
              </button>

              <div className="flex w-full items-center justify-end gap-3 md:w-auto">
                {answered && r && !isLive && (
                  <div className="mr-1 min-w-[88px] text-right">
                    <div
                      className="text-[22px] leading-none font-semibold tabular-nums"
                      style={{ color: r.rate === null ? undefined : rateColor(r.rate) }}
                    >
                      {r.rate === null ? "--" : `${r.rate}%`}
                    </div>
                    <div className="mt-1 flex items-center justify-end gap-1 text-xs text-muted">
                      提交 {r.submitted} 人
                      {r.pending > 0 && <Sparkles className="size-3 text-pending" />}
                    </div>
                  </div>
                )}
                {isLive ? (
                  <ActionButton
                    variant="accent"
                    onClick={h.onResume}
                    icon={<span className="size-2 animate-pulse rounded-full bg-white" />}
                  >
                    作答中 · 返回
                  </ActionButton>
                ) : answered ? (
                  <>
                    <IconButton label="重新作答" onClick={() => h.onRestart([id])}>
                      <RotateCcw className="size-4" />
                    </IconButton>
                    <ActionButton variant="outline" onClick={() => h.onViewQuestion(id)}>
                      查看结果 <ChevronRight className="-mr-1 size-4" />
                    </ActionButton>
                  </>
                ) : (
                  <>
                    {q.custom && (
                      <IconButton label="删除此题" onClick={() => h.onRemoveQuestion(id)}>
                        <Trash2 className="size-4" />
                      </IconButton>
                    )}
                    <ActionButton
                      variant="accent"
                      onClick={() => h.onStart([id])}
                      icon={<Play className="size-3.5 fill-current" />}
                    >
                      开始作答
                    </ActionButton>
                  </>
                )}
              </div>
            </li>
          );
        })}
      </ol>

      {selected.length > 0 && (
        <div className="pointer-events-none sticky bottom-4 z-10 flex justify-center">
          <div className="animate-rise pointer-events-auto flex w-full max-w-[860px] flex-wrap items-center gap-x-5 gap-y-3 rounded-[24px] bg-ink px-5 py-3.5 text-white shadow-pop">
            <div className="min-w-0 flex-1">
              <div className="flex items-baseline gap-2">
                <span className="text-lg font-semibold tabular-nums">
                  已选 {selected.length} 题
                </span>
                <span className="truncate text-sm text-white/55">
                  第 {rangeLabel(nos(selected))} 题
                </span>
              </div>
              {selectedAnswered.length > 0 && (
                <div className="mt-0.5 text-xs text-[#ffb4a8]">
                  含 {selectedAnswered.length} 道已答题，重新作答会清空其数据
                </div>
              )}
            </div>
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => setPicked([])}
                aria-label="取消选择"
                className="grid size-10 place-items-center rounded-full text-white/70 transition hover:bg-white/10 hover:text-white"
              >
                <X className="size-4" />
              </button>
              {selectedAnswered.length > 0 && (
                <button
                  type="button"
                  onClick={() => h.onClear(selectedAnswered)}
                  className="flex items-center gap-1.5 rounded-full px-4 py-2.5 text-sm font-medium text-[#ffb4a8] transition hover:bg-white/10"
                >
                  <Trash2 className="size-4" /> 清除数据
                </button>
              )}
              <button
                type="button"
                onClick={() => h.onStart(selected)}
                className="flex items-center gap-1.5 rounded-full bg-accent py-2.5 pr-5 pl-4 text-sm font-semibold text-white shadow-[0_6px_16px_-6px_rgb(47_107_255/0.8)] transition hover:brightness-110"
              >
                <Play className="size-3.5 fill-current" />
                {selected.length === total
                  ? "整份开始"
                  : selected.length === 1
                    ? "开始作答"
                    : `一起作答 ${selected.length} 题`}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function Pill({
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
      type="button"
      onClick={onClick}
      disabled={disabled}
      className="rounded-full bg-white px-4 py-2 text-sm font-medium text-ink-2 ring-1 ring-line transition ring-inset hover:text-ink hover:ring-faint disabled:opacity-40"
    >
      {children}
    </button>
  );
}

function IconButton({
  label,
  children,
  onClick,
}: {
  label: string;
  children: React.ReactNode;
  onClick: () => void;
}) {
  return (
    <button
      type="button"
      aria-label={label}
      title={label}
      onClick={onClick}
      className="grid size-10 place-items-center rounded-full border border-line text-ink-2 transition hover:border-faint hover:text-ink"
    >
      {children}
    </button>
  );
}
