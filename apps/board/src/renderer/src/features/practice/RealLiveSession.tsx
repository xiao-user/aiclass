import { useEffect, useMemo, useRef, useState } from 'react';
import type { ItemView, LessonView } from '../../../../shared/board-view';
import { RawButton } from '@/components/ui/primitives';
import { IconCheckmark1, IconClock, IconEye, IconEyeOff, IconFlag } from '@/design/icons';
import { LocalImage } from '@/design/LocalImage';
import { MathText } from '@/design/MathText';
import Header from './Header';
import { KIND_LABEL } from './real-adapter';
import { fmtTime } from './types';
import { Avatar, Chip, useElapsed } from './ui';

type Filter = 'all' | 'done' | 'todo';

interface Props {
  lesson: LessonView;
  openItems: readonly ItemView[];
  onEnd: () => void;
  onTool: (action: 'back' | 'min' | 'close') => void;
}

export default function RealLiveSession({ lesson, openItems, onEnd, onTool }: Props) {
  const [fallbackStart] = useState(() => Date.now());
  const startedAt = openItems[0]?.openedAt ?? fallbackStart;
  const elapsed = useElapsed(startedAt);
  const single = openItems.length === 1;
  const [filter, setFilter] = useState<Filter>('all');
  const [showQuestions, setShowQuestions] = useState(single);
  const [confirming, setConfirming] = useState(false);
  const confirmTimer = useRef(0);

  useEffect(() => () => window.clearTimeout(confirmTimer.current), []);

  const students = lesson.students;
  const doneCount = students.filter((s) => s.openCount > 0 && s.submittedOpen >= s.openCount).length;
  const totalCount = students.length;
  const todoCount = Math.max(0, totalCount - doneCount);
  const pct = totalCount ? Math.round((doneCount / totalCount) * 100) : 0;

  const visible = useMemo(
    () =>
      students.filter((s) => {
        const isDone = s.openCount > 0 && s.submittedOpen >= s.openCount;
        if (filter === 'all') return true;
        return filter === 'done' ? isDone : !isDone;
      }),
    [students, filter],
  );

  const end = () => {
    if (todoCount > 0 && !confirming) {
      setConfirming(true);
      window.clearTimeout(confirmTimer.current);
      confirmTimer.current = window.setTimeout(() => setConfirming(false), 3500);
      return;
    }
    onEnd();
  };

  const filters: { key: Filter; label: string; n: number }[] = [
    { key: 'all', label: '全部', n: totalCount },
    { key: 'done', label: '已提交', n: doneCount },
    { key: 'todo', label: '未提交', n: todoCount },
  ];

  const title = openItems[0]?.exerciseTitle?.trim() || lesson.title?.trim() || '随堂练习';

  return (
    <div className="flex h-full flex-col bg-canvas text-ink">
      <main className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
        <div className="mx-auto max-w-[1480px] space-y-6 px-5 pt-6 pb-16 md:px-8 md:pt-8">
          <section className="relative overflow-hidden rounded-[28px] bg-hero p-6 text-hero-fg shadow-card md:p-8">
            <div
              aria-hidden="true"
              className="hero-glow pointer-events-none absolute -top-40 right-10 size-[420px] rounded-full opacity-50 blur-3xl"
            />
            <div className="relative flex flex-wrap items-end justify-between gap-6">
              <div>
                <div className="flex items-center gap-2 text-xs font-medium tracking-[0.18em] text-white/55">
                  <span className="relative flex size-2">
                    <span className="absolute inset-0 animate-ping rounded-full bg-live-dot opacity-70" />
                    <span className="relative size-2 rounded-full bg-live-dot" />
                  </span>
                  作答进行中
                </div>
                <h1 className="mt-2 font-serif text-2xl font-semibold md:text-[28px]">{title}</h1>
                <div className="mt-1.5 text-sm text-white/55">
                  {single
                    ? `第 ${openItems[0]?.printedNumber ?? openItems[0]?.position ?? 1} 题`
                    : `共 ${openItems.length} 道题`}
                </div>
              </div>
              <dl className="flex flex-wrap gap-x-10 gap-y-4">
                <Big label="已提交" value={doneCount} unit="人" accent />
                <Big label="未提交" value={todoCount} unit="人" dim={todoCount === 0} />
                <div>
                  <dt className="flex items-center gap-1.5 text-xs text-white/55">
                    <IconClock className="size-3.5" /> 作答计时
                  </dt>
                  <dd className="mt-1.5 text-[44px] leading-none font-semibold tracking-[-0.03em] tabular-nums">
                    {fmtTime(elapsed)}
                  </dd>
                </div>
              </dl>
            </div>
            <div className="relative mt-7">
              <div className="h-1.5 overflow-hidden rounded-full bg-white/10">
                <i
                  className="block h-full rounded-full bg-live-dot transition-[width] duration-700"
                  style={{ width: `${pct}%` }}
                />
              </div>
            </div>
          </section>

          {showQuestions && (
            <section
              aria-label="题目"
              className="animate-rise rounded-[28px] border border-line bg-surface p-5 shadow-card md:p-6"
            >
              <div className="mb-4 flex items-baseline justify-between">
                <h2 className="font-serif text-lg font-semibold">{single ? '当前题目' : '题目'}</h2>
                {!single && <span className="text-xs text-muted-foreground">{openItems.length} 道</span>}
              </div>
              {single && openItems[0] ? (
                <div className="flex gap-5">
                  <span className="font-serif text-[40px] leading-none font-semibold">
                    {String(openItems[0].printedNumber ?? openItems[0].position ?? 1).padStart(2, '0')}
                  </span>
                  <div className="min-w-0 flex-1">
                    <Chip>{KIND_LABEL[openItems[0].kind] ?? openItems[0].kind}</Chip>
                    {openItems[0].stem && (
                      <div className="mt-3 text-[17px] leading-8 text-ink">
                        <MathText text={openItems[0].stem} />
                      </div>
                    )}
                    {openItems[0].figureUrls.length > 0 && (
                      <div className="mt-3 flex flex-wrap gap-3">
                        {openItems[0].figureUrls.map((url, idx) => (
                          <LocalImage
                            key={`${url}-${idx}`}
                            url={url}
                            alt="题目配图"
                            className="max-h-[340px] rounded-2xl border border-line object-contain"
                          />
                        ))}
                      </div>
                    )}
                    {openItems[0].options.length > 0 && (
                      <div className="mt-4 grid gap-2.5 sm:grid-cols-2">
                        {openItems[0].options.map((opt) => (
                          <span
                            key={opt.key}
                            className="rounded-2xl border border-line px-4 py-3 text-[15px] text-ink-2"
                          >
                            {opt.key.toUpperCase()}. {opt.text && <MathText text={opt.text} />}
                          </span>
                        ))}
                      </div>
                    )}
                  </div>
                </div>
              ) : (
                <ol className="scrollbar-thin overscroll-contain grid max-h-[360px] gap-3 overflow-y-auto pr-1 lg:grid-cols-2">
                  {openItems.map((item, idx) => (
                    <li key={item.itemId} className="flex gap-3 rounded-2xl border border-line-2 p-4">
                      <span className="font-serif text-lg leading-none font-semibold text-faint">
                        {String(item.printedNumber ?? item.position ?? idx + 1).padStart(2, '0')}
                      </span>
                      <div className="min-w-0 flex-1">
                        <Chip>{KIND_LABEL[item.kind] ?? item.kind}</Chip>
                        {item.stem && (
                          <div className="mt-2 line-clamp-3 text-sm leading-6 text-ink-2">
                            <MathText text={item.stem} />
                          </div>
                        )}
                      </div>
                    </li>
                  ))}
                </ol>
              )}
            </section>
          )}

          <section aria-labelledby="roster-title">
            <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
              <h2 id="roster-title" className="font-serif text-xl font-semibold">
                学生作答状态
              </h2>
              <div
                role="radiogroup"
                aria-label="筛选"
                className="flex rounded-full bg-surface p-1 ring-1 ring-line ring-inset"
              >
                {filters.map((f) => (
                  <RawButton
                    key={f.key}
                    role="radio"
                    aria-checked={filter === f.key}
                    onClick={() => setFilter(f.key)}
                    className={`rounded-full px-4 py-1.5 text-sm font-medium transition ${
                      filter === f.key ? 'bg-hero text-hero-fg' : 'text-muted-foreground hover:text-ink'
                    }`}
                  >
                    {f.label} <span className="tabular-nums opacity-70">{f.n}</span>
                  </RawButton>
                ))}
              </div>
            </div>

            <ul className="grid grid-cols-[repeat(auto-fill,minmax(124px,1fr))] gap-3">
              {visible.map((s) => {
                const isDone = s.openCount > 0 && s.submittedOpen >= s.openCount;
                return (
                  <li
                    key={s.seat}
                    className={`relative flex flex-col items-center rounded-[22px] border px-3 pt-5 pb-4 text-center transition-colors duration-500 ${
                      isDone ? 'border-correct/25 bg-surface shadow-card' : 'border-dashed border-line bg-surface/50'
                    }`}
                  >
                    <span className="relative">
                      <Avatar
                        name={s.seat || s.name}
                        className={`size-14 text-base transition ${isDone ? '' : 'opacity-45 grayscale'}`}
                      />
                      {isDone && (
                        <span className="animate-pop absolute -right-1 -bottom-1 grid size-6 place-items-center rounded-full bg-correct text-white ring-[3px] ring-surface">
                          <IconCheckmark1 className="size-3.5" strokeWidth={3} />
                        </span>
                      )}
                    </span>
                    <span
                      className={`mt-3 truncate max-w-full text-[15px] font-medium ${isDone ? 'text-ink' : 'text-muted-foreground'}`}
                    >
                      {s.name}
                    </span>
                    <span className={`mt-1 text-xs tabular-nums ${isDone ? 'text-correct' : 'text-faint'}`}>
                      {isDone ? '已提交' : s.submittedOpen > 0 ? `${s.submittedOpen}/${s.openCount} 题` : '作答中'}
                    </span>
                  </li>
                );
              })}
            </ul>
            {!visible.length && (
              <p className="py-16 text-center text-sm text-muted-foreground">
                {totalCount === 0 ? '暂无学生加入课堂' : filter === 'todo' ? '全部学生已提交' : '暂无学生提交'}
              </p>
            )}
          </section>
        </div>
      </main>

      <Header
        title="课堂作答"
        onTool={onTool}
        center={
          <RawButton
            type="button"
            onClick={() => setShowQuestions((v) => !v)}
            aria-pressed={showQuestions}
            className="flex items-center gap-2 rounded-full border border-line bg-surface px-4 py-2 text-sm font-medium text-ink-2 transition hover:border-faint hover:text-ink"
          >
            {showQuestions ? <IconEyeOff className="size-4" /> : <IconEye className="size-4" />}
            {showQuestions ? '隐藏题目' : '显示题目'}
          </RawButton>
        }
        actions={
          <RawButton
            type="button"
            onClick={end}
            className={`mr-2 flex items-center gap-2 rounded-full py-2 pr-5 pl-4 text-sm font-medium text-white transition ${
              confirming ? 'bg-wrong hover:brightness-110' : 'bg-primary shadow-accent hover:brightness-110'
            }`}
          >
            <IconFlag className="size-4" />
            {confirming ? `仍有 ${todoCount} 人未提交，确认结束` : '结束答题'}
          </RawButton>
        }
      />
    </div>
  );
}

function Big({
  label,
  value,
  unit,
  accent,
  dim,
}: {
  label: string;
  value: number;
  unit: string;
  accent?: boolean;
  dim?: boolean;
}) {
  return (
    <div>
      <dt className="text-xs text-white/55">{label}</dt>
      <dd className="mt-1.5 flex items-baseline gap-1">
        <span
          className={`text-[44px] leading-none font-semibold tracking-[-0.03em] tabular-nums ${
            accent ? 'text-live-dot' : dim ? 'text-white/30' : ''
          }`}
        >
          {value}
        </span>
        <span className="text-sm text-white/55">{unit}</span>
      </dd>
    </div>
  );
}
