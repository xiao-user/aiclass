import { useEffect, useState, type ReactNode, type RefObject } from 'react';
import { RawButton } from '@/components/ui/primitives';
import {
  IconCheckmark1,
  IconChevronDown,
  IconChevronRight,
  IconImages,
  IconLightbulb,
  IconSparkles,
  IconStar,
} from '@/design/icons';
import { LocalImage } from '@/design/LocalImage';
import { MathText } from '@/design/MathText';
import { type Orientation, OrientedImage } from './ImageViewer';
import { totalRotation } from './AnswerGallery';
import {
  type Counts,
  type Question,
  type Submission,
  answerLabel,
  percentage,
  rateColor,
  rateText,
  statusDefs,
} from './types';
import { AiChip, Chip, DistributionBar } from './ui';
import { CustomChoices, QuestionVisual } from './QuestionVisual';

export interface GalleryInfo {
  submissions: Submission[];
  views: Record<string, Orientation>;
  excellent: number;
}

interface Props {
  questions: Question[];
  counts: Counts[];
  scrollRoot: RefObject<HTMLElement | null>;
  onDetail: (index: number, el: HTMLButtonElement) => void;
  gallery?: GalleryInfo[] | undefined;
  onGallery?: ((index: number) => void) | undefined;
  renderActions?: ((q: Question, index: number) => ReactNode) | undefined;
}

const difficultyTone: Record<string, string> = {
  容易: 'text-green-11',
  中等: 'text-amber-11',
  较难: 'text-red-11',
};

export default function QuestionsView({
  questions,
  counts,
  scrollRoot,
  onDetail,
  gallery,
  onGallery,
  renderActions,
}: Props) {
  const [openedState, setOpenedState] = useState<{ key: Question[]; set: Set<number> }>({
    key: questions,
    set: new Set(),
  });
  const opened = openedState.key === questions ? openedState.set : new Set<number>();
  const [active, setActive] = useState(0);

  useEffect(() => {
    const root = scrollRoot.current;
    if (!root) return;
    let raf = 0;
    const onScroll = () => {
      cancelAnimationFrame(raf);
      raf = requestAnimationFrame(() => {
        const top = root.getBoundingClientRect().top + 140;
        let idx = 0;
        questions.forEach((_, i) => {
          const el = document.getElementById(`question-${i}`);
          if (el && el.getBoundingClientRect().top <= top) idx = i;
        });
        setActive(idx);
      });
    };
    onScroll();
    root.addEventListener('scroll', onScroll, { passive: true });
    return () => {
      root.removeEventListener('scroll', onScroll);
      cancelAnimationFrame(raf);
    };
  }, [questions, scrollRoot]);

  const jump = (i: number) => {
    const root = scrollRoot.current;
    const el = document.getElementById(`question-${i}`);
    if (!root || !el) return;
    root.scrollTo({
      top: root.scrollTop + el.getBoundingClientRect().top - root.getBoundingClientRect().top - 24,
      behavior: 'smooth',
    });
    el.querySelector<HTMLElement>('h3')?.focus({ preventScroll: true });
  };

  const toggle = (key: number) =>
    setOpenedState((prev) => {
      const base = prev.key === questions ? prev.set : new Set<number>();
      const next = new Set(base);
      if (next.has(key)) next.delete(key);
      else next.add(key);
      return { key: questions, set: next };
    });

  return (
    <section
      id="view-question"
      role="tabpanel"
      aria-labelledby="questions-title"
      className="grid gap-8 lg:grid-cols-[272px_minmax(0,1fr)]"
    >
      <aside className="hidden lg:block">
        <div className="sticky top-6 rounded-[24px] border border-border bg-card p-5 shadow-card">
          <div className="flex items-baseline justify-between">
            <h2 id="questions-title" className="font-serif text-lg font-semibold">
              各题答题情况
            </h2>
            <span className="text-xs text-muted-foreground">{questions.length} 道</span>
          </div>
          <ol className="mt-4 space-y-0.5">
            {questions.map((q, i) => {
              const c = counts[i] ?? { correct: 0, partial: 0, wrong: 0, blank: 0, pending: 0 };
              const base = c.correct + c.partial + c.wrong + c.blank;
              const r = percentage(c.correct, base);
              const isActive = i === active;
              return (
                <li key={q.itemId ?? q.originalIndex}>
                  <RawButton
                    type="button"
                    onClick={() => jump(i)}
                    aria-current={isActive ? 'true' : undefined}
                    className={`group grid w-full grid-cols-[28px_1fr_auto] items-center gap-3 rounded-xl px-2.5 py-2 text-left transition ${
                      isActive ? 'bg-hero text-white' : 'hover:bg-muted'
                    }`}
                  >
                    <span
                      className={`text-xs font-semibold tabular-nums ${isActive ? 'text-white/60' : 'text-slate-10'}`}
                    >
                      {String(q.no).padStart(2, '0')}
                    </span>
                    <span className="min-w-0">
                      <span className="flex items-center gap-1.5 text-[13px] font-medium">
                        {q.type}
                        {c.pending > 0 && (
                          <IconSparkles className={`size-3 ${isActive ? 'text-pending-light' : 'text-violet-11'}`} />
                        )}
                      </span>
                      <span
                        className={`mt-1.5 block h-1 overflow-hidden rounded-full ${isActive ? 'bg-white/15' : 'bg-muted'}`}
                      >
                        <i
                          className="block h-full rounded-full transition-[width] duration-500"
                          style={{ width: `${base ? r : 0}%`, background: rateColor(r) }}
                        />
                      </span>
                    </span>
                    <span className="w-10 text-right text-[13px] font-semibold tabular-nums">
                      {q.voided ? '作废' : rateText(c.correct, base)}
                    </span>
                  </RawButton>
                </li>
              );
            })}
          </ol>
        </div>
      </aside>

      <div className="min-w-0">
        <h2 className="mb-5 font-serif text-2xl font-semibold lg:sr-only">各题答题情况</h2>
        <div className="space-y-5">
          {questions.map((q, i) => (
            <QuestionCard
              key={q.itemId ?? q.originalIndex}
              q={q}
              i={i}
              c={counts[i] ?? { correct: 0, partial: 0, wrong: 0, blank: 0, pending: 0 }}
              open={opened.has(q.originalIndex)}
              onToggle={() => toggle(q.originalIndex)}
              onDetail={onDetail}
              gallery={gallery?.[i]}
              onGallery={onGallery ? () => onGallery(i) : undefined}
              actions={renderActions?.(q, i)}
            />
          ))}
        </div>
      </div>
    </section>
  );
}

function QuestionCard({
  q,
  i,
  c,
  open,
  onToggle,
  onDetail,
  gallery,
  onGallery,
  actions,
}: {
  q: Question;
  i: number;
  c: Counts;
  open: boolean;
  onToggle: () => void;
  onDetail: Props['onDetail'];
  gallery?: GalleryInfo | undefined;
  onGallery?: (() => void) | undefined;
  actions?: ReactNode;
}) {
  const statuses = statusDefs.filter(
    (x) => (x.key !== 'pending' || c.pending > 0) && (x.key !== 'partial' || c.partial > 0),
  );
  const base = c.correct + c.partial + c.wrong + c.blank;
  const isChoice = q.type === '单选题' || q.type === '多选题' || q.type === '判断题';
  const panelId = `analysis-${i}`;

  return (
    <article
      id={`question-${i}`}
      aria-labelledby={`question-heading-${i}`}
      className="overflow-hidden rounded-[28px] border border-border bg-card shadow-card"
    >
      <header className="flex flex-wrap items-start justify-between gap-x-6 gap-y-4 px-6 pt-6 md:px-8 md:pt-7">
        <h3 id={`question-heading-${i}`} tabIndex={-1} className="flex items-center gap-4 outline-none">
          <span className="font-serif text-[44px] leading-none font-semibold tracking-tight text-foreground">
            <span className="sr-only">第</span>
            {String(q.no).padStart(2, '0')}
            <span className="sr-only">题</span>
          </span>
          <span className="flex flex-col gap-1.5">
            <span className="flex flex-wrap items-center gap-2">
              <Chip>{q.type}</Chip>
              {q.voided && <Chip tone="pending">已作废</Chip>}
              {q.ai && <AiChip state={c.pending > 0 ? 'grading' : 'done'} done={0} total={0} />}
            </span>
            {q.difficulty && (
              <span className="text-xs text-muted-foreground">
                难度 <b className={`font-semibold ${difficultyTone[q.difficulty] ?? ''}`}>{q.difficulty}</b>
              </span>
            )}
          </span>
        </h3>
        <div className="text-right">
          <div className="text-xs text-muted-foreground">本题正确率</div>
          <div className="mt-1 text-[32px] leading-none font-semibold tracking-[-0.03em] tabular-nums">
            {q.voided ? '--' : rateText(c.correct, base)}
          </div>
        </div>
      </header>

      <div className="px-6 pt-5 md:px-8">
        <DistributionBar parts={statuses.map((s) => ({ ...s, n: c[s.key] }))} />
        <div className="mt-3 flex flex-wrap gap-x-5 gap-y-1.5">
          {statuses.map((s) => (
            <span
              key={s.key}
              className={`flex items-center gap-1.5 text-[13px] ${s.key === 'pending' ? 'text-violet-11' : 'text-muted-foreground'}`}
            >
              <i className="size-2 rounded-full" style={{ background: s.color }} />
              {s.label}
              <b className={`font-semibold tabular-nums ${s.key === 'pending' ? 'text-violet-11' : 'text-foreground'}`}>
                {c[s.key]}
              </b>
              <span className="text-slate-10">人</span>
            </span>
          ))}
        </div>
      </div>

      <div className="mx-6 mt-6 border-t border-muted md:mx-8" />

      <div className="px-6 py-6 md:px-8">
        {q.custom ? (
          <div className="text-[16px] leading-8 text-foreground">
            <QuestionVisual q={q} />
          </div>
        ) : (
          <>
            {q.stem && (
              <div className="text-[16px] leading-8 text-foreground">
                <MathText text={q.stem} />
              </div>
            )}
            {q.figureUrls && q.figureUrls.length > 0 && (
              <div className="mt-4 flex flex-wrap gap-3">
                {q.figureUrls.map((url, idx) => (
                  <LocalImage
                    key={`${url}-${idx}`}
                    url={url}
                    alt={`第 ${q.no} 题配图 ${idx + 1}`}
                    className="max-h-[360px] max-w-full rounded-2xl border border-border bg-slate-2 object-contain"
                  />
                ))}
              </div>
            )}
          </>
        )}

        {q.custom && q.choices.length > 0 && <CustomChoices q={q} />}

        {!q.custom &&
          q.choices.length > 0 &&
          (isChoice ? (
            <div className="mt-5 grid gap-2.5 sm:grid-cols-2">
              {q.choices.map((choice, k) => {
                const letter = String.fromCharCode(65 + k);
                const correct = q.answer.split(/[、,\s]+/).includes(letter) || q.answer === choice;
                return (
                  <div
                    key={`${letter}-${k}`}
                    className={`flex items-center gap-3 rounded-2xl border px-4 py-3 text-[15px] ${
                      correct ? 'border-green-11/30 bg-green-3 text-foreground' : 'border-border text-muted-foreground'
                    }`}
                  >
                    <b
                      className={`grid size-7 shrink-0 place-items-center rounded-full text-xs font-semibold ${
                        correct ? 'bg-green-11 text-white' : 'bg-muted text-muted-foreground'
                      }`}
                    >
                      {letter}
                    </b>
                    <span className="min-w-0 flex-1">
                      <MathText text={choice.replace(/^[A-Z]\.\s*/, '')} />
                      {correct && <span className="sr-only">（正确选项）</span>}
                    </span>
                    {correct && <IconCheckmark1 aria-hidden="true" className="size-4 shrink-0 text-green-11" />}
                  </div>
                );
              })}
            </div>
          ) : (
            <div className="mt-4 flex flex-wrap gap-2">
              {q.choices.map((choice) => (
                <span
                  key={choice}
                  className="rounded-full border border-border bg-slate-2 px-3.5 py-1.5 text-sm text-muted-foreground"
                >
                  {choice}
                </span>
              ))}
            </div>
          ))}

        {gallery && gallery.submissions.length > 0 && onGallery && (
          <RawButton
            type="button"
            onClick={onGallery}
            className="group mt-6 flex w-full items-center gap-4 rounded-2xl border border-border p-3 pr-5 text-left transition hover:border-primary/40 hover:bg-brand-3/40"
          >
            <span className="flex -space-x-3">
              {gallery.submissions.slice(0, 5).map((sub) => (
                <span
                  key={sub.name}
                  className="relative h-16 w-12 overflow-hidden rounded-lg bg-muted ring-2 ring-card"
                >
                  <OrientedImage
                    src={sub.src}
                    rotation={totalRotation(sub, gallery.views[sub.name])}
                    flip={!!gallery.views[sub.name]?.flip}
                    className="absolute inset-0"
                    animate={false}
                  />
                </span>
              ))}
            </span>
            <span className="min-w-0 flex-1">
              <span className="flex items-center gap-2 font-medium text-foreground">
                <IconImages className="size-4 text-primary" /> 全部作答
                <span className="text-sm font-normal text-muted-foreground">{gallery.submissions.length} 份图片</span>
              </span>
              {gallery.excellent > 0 && (
                <span className="mt-1 flex items-center gap-1 text-xs text-amber-11">
                  <IconStar className="size-3 fill-current" /> 优秀 {gallery.excellent}
                </span>
              )}
            </span>
            <IconChevronRight className="size-5 text-slate-10 transition group-hover:translate-x-0.5 group-hover:text-primary" />
          </RawButton>
        )}

        {answerLabel(q) && (
          <div className="mt-6 rounded-2xl bg-slate-2 p-5 ring-1 ring-muted ring-inset">
            <div className="mb-2 flex items-center gap-2 text-xs font-semibold tracking-[0.12em] text-green-11">
              <IconCheckmark1 className="size-3.5" /> 参考答案
            </div>
            <p className="text-[15px] leading-7 text-muted-foreground">
              <MathText text={answerLabel(q)} />
            </p>
          </div>
        )}

        {q.analysis.length > 0 && (
          <div id={panelId} role="region" aria-label="解析" hidden={!open} className="animate-rise mt-4 space-y-4">
            {q.knowledge && (
              <div className="flex flex-wrap items-center gap-2 text-sm">
                <span className="text-xs font-semibold tracking-[0.12em] text-muted-foreground">知识点</span>
                {q.knowledge.split(/[，、]/).map((k) => (
                  <span key={k} className="rounded-full bg-muted px-3 py-1 text-[13px] text-muted-foreground">
                    {k}
                  </span>
                ))}
              </div>
            )}
            <div className="rounded-2xl border border-border p-5">
              <div className="mb-3 flex items-center gap-2 text-xs font-semibold tracking-[0.12em] text-amber-11">
                <IconLightbulb className="size-3.5" /> 解析
              </div>
              <div className="space-y-3 text-[15px] leading-7 text-muted-foreground">
                {q.analysis.map((p, k) => {
                  const m = p.match(/^(示例[一二]：)(.*)$/s);
                  return (
                    <p key={k}>
                      {m ? (
                        <>
                          <strong className="font-semibold text-foreground">{m[1]}</strong>
                          {m[2]}
                        </>
                      ) : (
                        p
                      )}
                    </p>
                  );
                })}
              </div>
            </div>
          </div>
        )}
      </div>

      <footer className="flex flex-wrap items-center justify-between gap-3 border-t border-muted bg-slate-2/60 px-6 py-3.5 md:px-8">
        <div className="flex flex-wrap items-center gap-2">
          {q.analysis.length > 0 && (
            <RawButton
              type="button"
              onClick={onToggle}
              aria-expanded={open}
              aria-controls={panelId}
              className="flex items-center gap-1.5 rounded-full px-3 py-2 text-sm font-medium text-muted-foreground transition hover:bg-muted hover:text-foreground"
            >
              {open ? '收起解析' : '展开解析'}
              <IconChevronDown className={`size-4 transition ${open ? 'rotate-180' : ''}`} />
            </RawButton>
          )}
          {actions}
        </div>
        <RawButton
          type="button"
          aria-haspopup="dialog"
          aria-label={`查看第 ${q.no} 题答题详情`}
          onClick={(e) => onDetail(i, e.currentTarget)}
          className="group flex items-center gap-1.5 rounded-full bg-foreground py-2 pr-3 pl-4 text-sm font-medium text-card transition hover:opacity-90"
        >
          查看答题详情
          <IconChevronRight className="size-4 transition group-hover:translate-x-0.5" />
        </RawButton>
      </footer>
    </article>
  );
}
