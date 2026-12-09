import { RawButton } from '@/components/ui/primitives';
import { IconClock, IconUsers } from '@/design/icons';
import { groupSizes } from './demo-data';
import { ScoreBadge } from './StudentView';
import { type Student, fmtTime, percentage, rateColor } from './types';
import { Avatar } from './ui';

function statsFor(list: Student[]) {
  const r = list.flatMap((s) => s.results);
  const correct = r.filter((x) => x === 'correct').length;
  const wrong = r.filter((x) => x === 'wrong').length;
  const blank = r.filter((x) => x === 'blank').length;
  const active = list.filter((s) => s.results.some((x) => x !== 'blank'));
  return {
    correct,
    wrong,
    blank,
    rate: percentage(correct, r.length),
    time: fmtTime(active.length ? Math.round(active.reduce((a, s) => a + s.seconds, 0) / active.length) : 0),
  };
}

export default function GroupView({
  students,
  onScore,
  scores = {},
}: {
  students: Student[];
  onScore: (name: string) => void;
  scores?: Record<string, number>;
}) {
  const rows = groupSizes.map((memberCount, i) => {
    const members = students.filter((s) => s.group === i + 1);
    return {
      index: i + 1,
      name: `第${i + 1}小组`,
      members,
      memberCount,
      interactionCount: memberCount * 2,
      ...statsFor(members),
    };
  });
  const best = Math.max(...rows.map((r) => r.rate));

  return (
    <section id="view-group" role="tabpanel" aria-labelledby="group-title">
      <div className="mb-5">
        <h2 id="group-title" className="font-serif text-2xl font-semibold">
          全部小组答题情况
        </h2>
        <p className="mt-1 text-sm text-muted-foreground">共 {rows.length} 个小组</p>
      </div>

      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
        {rows.map((r) => (
          <article key={r.name} className="flex flex-col rounded-[28px] border border-line bg-surface p-6 shadow-card">
            <header className="flex items-start justify-between gap-3">
              <div>
                <div className="text-xs font-medium tracking-[0.16em] text-faint">
                  {String(r.index).padStart(2, '0')}
                </div>
                <h3 className="mt-1 font-serif text-xl font-semibold">{r.name}</h3>
                <div className="mt-2 flex items-center gap-3 text-xs text-muted-foreground">
                  <span className="flex items-center gap-1">
                    <IconUsers className="size-3.5" /> {r.memberCount} 人
                  </span>
                  <span className="flex items-center gap-1">
                    <IconClock className="size-3.5" /> 平均 {r.time}
                  </span>
                </div>
              </div>
              {r.rate === best && (
                <span className="rounded-full bg-correct-soft px-2.5 py-1 text-xs font-medium text-correct">领先</span>
              )}
            </header>

            <div className="mt-6 flex items-center gap-5">
              <Ring value={r.rate} />
              <dl className="grid flex-1 grid-cols-2 gap-x-4 gap-y-3 text-sm">
                <Metric label="互动答题数" value={r.interactionCount} />
                <Metric label="答对题数" value={r.correct} color="var(--color-correct)" />
                <Metric label="答错题数" value={r.wrong} color="var(--color-wrong)" />
                <Metric label="未答题数" value={r.blank} />
              </dl>
            </div>

            <footer className="mt-6 flex items-center justify-between border-t border-line-2 pt-4">
              <div className="flex -space-x-2">
                {r.members.slice(0, 5).map((m) => (
                  <Avatar key={m.name} name={m.name} className="size-7 text-[10px] ring-2 ring-surface" />
                ))}
                {r.members.length > 5 && (
                  <span className="grid size-7 place-items-center rounded-full bg-line-2 text-[10px] font-medium text-muted-foreground ring-2 ring-surface">
                    +{r.members.length - 5}
                  </span>
                )}
              </div>
              <div className="flex items-center gap-2.5">
                <ScoreBadge value={scores[r.name] ?? 0} />
                <RawButton
                  type="button"
                  onClick={() => onScore(r.name)}
                  className="rounded-full bg-ink px-4 py-1.5 text-sm font-medium text-surface transition hover:opacity-90"
                >
                  评分
                </RawButton>
              </div>
            </footer>
          </article>
        ))}
      </div>
    </section>
  );
}

function Metric({ label, value, color }: { label: string; value: number; color?: string }) {
  return (
    <div>
      <dt className="text-xs text-muted-foreground">{label}</dt>
      <dd className="mt-0.5 text-lg font-semibold tabular-nums" style={color ? { color } : undefined}>
        {value}
      </dd>
    </div>
  );
}

function Ring({ value }: { value: number }) {
  const r = 38;
  const c = 2 * Math.PI * r;
  return (
    <div className="relative size-[96px] shrink-0" role="img" aria-label={`小组答题正确率 ${value}%`}>
      <svg viewBox="0 0 96 96" className="size-full -rotate-90">
        <circle cx="48" cy="48" r={r} fill="none" stroke="var(--color-line-2)" strokeWidth="8" />
        <circle
          cx="48"
          cy="48"
          r={r}
          fill="none"
          stroke={rateColor(value)}
          strokeWidth="8"
          strokeLinecap="round"
          strokeDasharray={c}
          strokeDashoffset={c * (1 - value / 100)}
          className="transition-[stroke-dashoffset] duration-700"
        />
      </svg>
      <div className="absolute inset-0 grid place-items-center">
        <div className="text-center leading-none">
          <span className="text-2xl font-semibold tracking-tight">{value}</span>
          <span className="text-xs text-muted-foreground">%</span>
          <div className="mt-1 text-[10px] text-muted-foreground">正确率</div>
        </div>
      </div>
    </div>
  );
}
