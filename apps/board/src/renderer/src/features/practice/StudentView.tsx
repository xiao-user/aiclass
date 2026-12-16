import { RawButton } from '@/components/ui/primitives';
import { IconSparkles } from '@/design/icons';
import { type Question, type Student, fmtDuration, percentage, rateColor, statusDefs } from './types';
import { Avatar } from './ui';

const colorOf = Object.fromEntries(statusDefs.map((s) => [s.key, s.color]));
const labelOf = Object.fromEntries(statusDefs.map((s) => [s.key, s.label]));

export default function StudentView({
  students,
  questions,
  onScore,
  scores = {},
}: {
  students: Student[];
  questions: Question[];
  onScore?: (name: string) => void;
  scores?: Record<string, number>;
}) {
  return (
    <section id="view-student" role="tabpanel" aria-labelledby="student-title">
      <div className="mb-5 flex flex-wrap items-end justify-between gap-3">
        <div>
          <h2 id="student-title" className="font-serif text-2xl font-semibold">
            全部学生答题情况
          </h2>
          <p className="mt-1 text-sm text-muted-foreground">共 {students.length} 名学生</p>
        </div>
        <div className="flex flex-wrap gap-x-4 gap-y-1 text-xs text-muted-foreground">
          {statusDefs.map((s) => (
            <span key={s.key} className="flex items-center gap-1.5">
              <i className="size-2.5 rounded-[3px]" style={{ background: s.color }} />
              {s.label}
            </span>
          ))}
        </div>
      </div>

      <div className="overflow-hidden rounded-[28px] border border-border bg-card shadow-card">
        <div className="scrollbar-thin overflow-x-auto overscroll-x-contain">
          <table className="w-full min-w-[780px] text-left text-sm">
            <thead>
              <tr className="border-b border-muted text-xs text-muted-foreground">
                <th scope="col" className="py-4 pr-4 pl-6 font-medium md:pl-8">
                  学生
                </th>
                <th scope="col" className="px-4 font-medium">
                  每题作答
                </th>
                <th scope="col" className="px-4 font-medium">
                  答对题数
                </th>
                <th scope="col" className="px-4 font-medium">
                  测练完成时长
                </th>
                <th scope="col" className="px-4 font-medium">
                  正确率
                </th>
                {onScore && (
                  <th scope="col" className="py-4 pr-6 pl-4 text-right font-medium md:pr-8">
                    操作
                  </th>
                )}
              </tr>
            </thead>
            <tbody>
              {students.map((s) => {
                const answered = s.results.filter((x) => x !== 'blank').length;
                const correct = s.results.filter((x) => x === 'correct').length;
                const pending = s.results.filter((x) => x === 'pending').length;
                const base = questions.length - pending;
                const rate = answered > pending && base ? percentage(correct, base) : null;
                const unstarted = answered === 0;
                return (
                  <tr key={s.name} className="border-b border-muted transition last:border-0 hover:bg-slate-2">
                    <td className="py-3.5 pr-4 pl-6 md:pl-8">
                      <div className="flex items-center gap-3">
                        <Avatar name={s.seat || s.name} />
                        <div>
                          <div className="font-medium text-foreground">{s.name}</div>
                          {s.group > 0 ? (
                            <div className="text-xs text-muted-foreground">第{s.group}小组</div>
                          ) : (
                            s.seat && <div className="text-xs text-muted-foreground">{s.seat} 号</div>
                          )}
                        </div>
                      </div>
                    </td>
                    <td className="px-4">
                      <div className="flex gap-1" aria-label="每题作答状态">
                        {s.results.map((r, j) => (
                          <i
                            key={j}
                            title={`第 ${questions[j]?.no ?? j + 1} 题 · ${labelOf[r]}`}
                            className="block h-5 w-2.5 rounded-[3px]"
                            style={{ background: colorOf[r], opacity: r === 'blank' ? 0.5 : 1 }}
                          />
                        ))}
                      </div>
                    </td>
                    <td className="px-4">
                      <div className="flex items-center gap-2">
                        {unstarted ? (
                          <span className="text-muted-foreground">未作答</span>
                        ) : (
                          <span className="font-semibold tabular-nums">{answered === pending ? '--' : correct}</span>
                        )}
                        {pending > 0 && (
                          <span className="inline-flex items-center gap-1 rounded-full bg-violet-3 px-2 py-0.5 text-xs text-violet-11">
                            <IconSparkles className="size-3" />
                            AI批改中 <b className="font-semibold">{pending} 题</b>
                          </span>
                        )}
                      </div>
                    </td>
                    <td className="px-4 text-muted-foreground tabular-nums">
                      {unstarted || s.seconds <= 0 ? <span className="text-slate-10">--</span> : fmtDuration(s.seconds)}
                    </td>
                    <td className="px-4">
                      {rate === null ? (
                        <span className="text-slate-10">--</span>
                      ) : (
                        <div className="flex items-center gap-3">
                          <span className="h-1.5 w-24 overflow-hidden rounded-full bg-muted">
                            <i
                              className="block h-full rounded-full"
                              style={{ width: `${rate}%`, background: rateColor(rate) }}
                            />
                          </span>
                          <b className="w-10 font-semibold tabular-nums">{rate}%</b>
                        </div>
                      )}
                    </td>
                    {onScore && (
                      <td className="py-3.5 pr-6 pl-4 text-right md:pr-8">
                        <div className="flex items-center justify-end gap-3">
                          <ScoreBadge value={scores[s.name] ?? 0} />
                          <RawButton
                            type="button"
                            onClick={() => onScore(s.name)}
                            className="rounded-full border border-border px-4 py-1.5 text-sm font-medium text-muted-foreground transition hover:border-foreground hover:bg-foreground hover:text-card"
                          >
                            评分
                          </RawButton>
                        </div>
                      </td>
                    )}
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </div>
    </section>
  );
}

export function ScoreBadge({ value }: { value: number }) {
  if (!value) return null;
  const pos = value > 0;
  return (
    <span
      key={value}
      title="课堂积分"
      className={`animate-pop rounded-full px-2.5 py-0.5 text-xs font-semibold tabular-nums ${
        pos ? 'bg-brand-3 text-primary' : 'bg-red-3 text-red-11'
      }`}
    >
      {pos ? '+' : ''}
      {value} 分
    </span>
  );
}
