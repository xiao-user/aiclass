import type { ReactNode } from 'react';
import { IconClock, IconListChecks, IconSparkles, IconUsers, IconZap } from '@/design/icons';
import { type Counts, type Question, type Student, fmtTime, percentage, rateText, statusDefs } from './types';
import { DistributionBar } from './ui';

export default function Overview({
  questions,
  students,
  counts,
  totalStudents,
}: {
  questions: Question[];
  students: Student[];
  counts: Counts[];
  totalStudents?: number;
}) {
  const headcount = totalStudents ?? students.length;
  const participants = students.filter((s) => s.results.some((x) => x !== 'blank'));
  const timed = participants.filter((s) => s.seconds > 0);
  const meanTime = timed.length ? Math.round(timed.reduce((a, t) => a + t.seconds, 0) / timed.length) : 0;
  const states = statusDefs
    .filter((x) => x.key !== 'pending')
    .map((x) => ({ ...x, n: counts.reduce((sum, c) => sum + c[x.key], 0) }))
    .filter((x) => x.key !== 'partial' || x.n > 0);
  const pending = counts.reduce((sum, c) => sum + c.pending, 0);
  const hasAi = questions.some((q) => q.ai);
  const fastest = timed.length ? Math.min(...timed.map((s) => s.seconds)) : 0;
  const total = states.reduce((sum, x) => sum + x.n, 0);
  const correct = states[0]?.n ?? 0;
  const rate = percentage(correct, total);

  return (
    <section aria-labelledby="overview-title" className="grid gap-4 lg:grid-cols-12">
      <h1 id="overview-title" className="sr-only">
        整体答题情况统计
      </h1>

      <div className="relative overflow-hidden rounded-[28px] bg-hero p-7 text-white shadow-card md:p-9 lg:col-span-7">
        <div
          aria-hidden="true"
          className="hero-glow pointer-events-none absolute -top-32 -right-24 size-[380px] rounded-full opacity-50 blur-3xl"
        />
        <div aria-hidden="true" className="hero-grid pointer-events-none absolute inset-0 opacity-[0.07]" />
        <div className="relative flex h-full flex-col">
          <span className="text-xs font-medium tracking-[0.22em] text-white/55">班级正确率</span>

          <div className="mt-6 flex flex-wrap items-end gap-x-6 gap-y-2">
            <div
              aria-live="polite"
              className="text-[88px] leading-[0.85] font-semibold tracking-[-0.045em] md:text-[112px]"
            >
              {total ? rate : '--'}
              {total > 0 && (
                <span className="ml-1 align-top text-[0.42em] font-medium tracking-normal text-white/60">%</span>
              )}
            </div>
            <div className="pb-2 text-sm text-white/60">
              答对 <b className="font-semibold text-white">{correct}</b> / {total} 题次
            </div>
          </div>

          <div className="mt-auto pt-10">
            <DistributionBar parts={states} className="h-2.5" />
            <div className="mt-4 flex flex-wrap gap-x-6 gap-y-2" aria-label="全班作答分布">
              {states.map((s) => (
                <span key={s.key} className="flex items-center gap-2 text-sm text-white/60">
                  <i className="size-2 rounded-full" style={{ background: s.color }} />
                  {s.label}
                  <b className="font-semibold text-white">{rateText(s.n, total)}</b>
                </span>
              ))}
            </div>
            {hasAi && (
              <p className="mt-5 border-t border-white/10 pt-4 text-xs leading-relaxed text-white/45">
                AI 批改中的作答暂不计入，批改完成后自动更新。
              </p>
            )}
          </div>
        </div>
      </div>

      <div className="grid grid-cols-2 gap-4 lg:col-span-5">
        <Stat icon={<IconListChecks className="size-4" />} label="试题数" value={questions.length} unit="道" />
        <Stat
          icon={<IconClock className="size-4" />}
          label="平均完成时长"
          value={timed.length ? fmtTime(meanTime) : '--'}
        />
        <Stat
          icon={<IconUsers className="size-4" />}
          label="参与答题"
          value={participants.length}
          unit={`/ ${headcount} 人`}
          sub={<Progress value={percentage(participants.length, headcount)} />}
        />
        {hasAi ? (
          <Stat
            icon={<IconSparkles className="size-4" />}
            label="AI 批改"
            value={pending > 0 ? pending : '已完成'}
            unit={pending > 0 ? '题次待批' : undefined}
            tone={pending > 0 ? 'pending' : undefined}
          />
        ) : (
          <Stat icon={<IconZap className="size-4" />} label="最快完成" value={timed.length ? fmtTime(fastest) : '--'} />
        )}
      </div>
    </section>
  );
}

function Progress({ value }: { value: number }) {
  return (
    <span className="flex items-center gap-2">
      <span className="h-1.5 flex-1 overflow-hidden rounded-full bg-muted">
        <i className="block h-full rounded-full bg-foreground" style={{ width: `${value}%` }} />
      </span>
      <span className="text-muted-foreground">{value}%</span>
    </span>
  );
}

function Stat({
  icon,
  label,
  value,
  unit,
  sub,
  tone,
}: {
  icon: ReactNode;
  label: string;
  value: ReactNode;
  unit?: string | undefined;
  sub?: ReactNode;
  tone?: 'pending' | undefined;
}) {
  return (
    <div className="flex flex-col rounded-[24px] border border-border bg-card p-5 shadow-card md:p-6">
      <div className="flex items-center gap-2 text-sm text-muted-foreground">
        <span
          className={`grid size-7 place-items-center rounded-full ${
            tone === 'pending' ? 'bg-violet-3 text-violet-11' : 'bg-muted text-muted-foreground'
          }`}
        >
          {icon}
        </span>
        {label}
      </div>
      <div className="mt-auto pt-6">
        <div className="flex items-baseline gap-1.5">
          <span
            className={`text-[40px] leading-none font-semibold tracking-[-0.03em] ${tone === 'pending' ? 'text-violet-11' : ''}`}
          >
            {value}
          </span>
          {unit && <span className="text-sm text-muted-foreground">{unit}</span>}
        </div>
        {sub && <div className="mt-2.5 text-xs text-muted-foreground">{sub}</div>}
      </div>
    </div>
  );
}
