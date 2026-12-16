import { useState } from 'react';
import { Dialog, DialogContent, DialogTitle } from '@/components/ui/dialog';
import { RawButton } from '@/components/ui/primitives';
import { type Bucket, type Counts, type Question, rateText } from './types';
import { Avatar, Chip } from './ui';

interface Props {
  index: number | null;
  question?: Question | undefined;
  counts?: Counts | undefined;
  buckets: Bucket[];
  onClose: () => void;
}

export default function DetailDialog({ index, question, counts, buckets, onClose }: Props) {
  const [selection, setSelection] = useState<{ index: number | null; key: string }>({ index: null, key: '' });

  const max = Math.max(1, ...buckets.map((b) => b.names.length));
  const largest = buckets.reduce<Bucket | undefined>(
    (a, b) => (!a || b.names.length > a.names.length ? b : a),
    buckets[0],
  );
  const selectedKey = selection.index === index ? selection.key : (largest?.key ?? '');
  const current = buckets.find((b) => b.key === selectedKey) ?? buckets[0];
  const title = current ? (current.key.length === 1 ? `选择 ${current.label} 的学生` : `${current.label}的学生`) : '';
  const base = counts ? counts.correct + counts.partial + counts.wrong + counts.blank : 0;

  return (
    <Dialog open={index !== null} onOpenChange={(open) => !open && onClose()}>
      <DialogContent
        aria-describedby={undefined}
        className="flex h-[min(720px,92dvh)] w-[min(980px,calc(100vw-32px))] max-w-none flex-col gap-0 overflow-hidden p-0 sm:max-w-[980px]"
      >
        {question && counts && index !== null && (
          <>
            <header className="flex flex-wrap items-center justify-between gap-4 border-b border-muted px-6 py-5 pr-14 md:px-8">
              <div className="flex items-center gap-4">
                <span className="font-serif text-3xl leading-none font-semibold">
                  {String(question.no).padStart(2, '0')}
                </span>
                <div>
                  <DialogTitle className="text-lg font-semibold">第 {question.no} 题答题详情</DialogTitle>
                  <div className="mt-1 flex items-center gap-2 text-xs text-muted-foreground">
                    <Chip>{question.type}</Chip>
                    <span>
                      本题正确率 <b className="font-semibold text-foreground">{rateText(counts.correct, base)}</b>
                    </span>
                  </div>
                </div>
              </div>
            </header>

            <div className="grid min-h-0 flex-1 grid-rows-[auto_minmax(0,1fr)] overflow-hidden md:grid-cols-[minmax(0,1.1fr)_minmax(0,1fr)] md:grid-rows-1">
              <div className="flex min-h-0 flex-col border-b border-muted p-6 md:border-r md:border-b-0 md:p-8">
                <div className="text-xs font-semibold tracking-[0.16em] text-muted-foreground">作答分布</div>
                <div
                  role="group"
                  aria-label="作答分布"
                  className="mt-8 flex h-[240px] items-stretch gap-3 md:h-auto md:min-h-0 md:flex-1 md:pb-2"
                >
                  {buckets.map((b) => {
                    const pressed = b.key === current?.key;
                    return (
                      <RawButton
                        key={b.key}
                        type="button"
                        aria-pressed={pressed}
                        aria-label={`${b.label}${b.correct ? '，正确选项' : ''}，${b.names.length} 人`}
                        onClick={() => setSelection({ index, key: b.key })}
                        className={`group flex min-w-0 flex-1 flex-col items-center gap-3 rounded-2xl p-2 transition ${
                          pressed ? 'bg-muted' : 'hover:bg-slate-2'
                        }`}
                      >
                        <span className="relative flex w-full flex-1 items-end justify-center">
                          <span
                            className="animate-grow relative w-full max-w-14 rounded-t-xl rounded-b-md transition-opacity"
                            style={{
                              height: `${Math.max((b.names.length / max) * 100, 2)}%`,
                              background: b.color,
                              opacity: pressed ? 1 : 0.55,
                            }}
                          >
                            <span className="absolute -top-7 left-1/2 -translate-x-1/2 text-sm font-semibold text-foreground tabular-nums">
                              {b.names.length}
                            </span>
                          </span>
                        </span>
                        <span
                          className={`text-center text-[13px] leading-tight ${pressed ? 'font-semibold text-foreground' : 'text-muted-foreground'}`}
                        >
                          {b.label}
                          {b.correct && (
                            <small className="mt-0.5 block text-[11px] font-medium text-green-11">正确</small>
                          )}
                        </span>
                      </RawButton>
                    );
                  })}
                </div>
              </div>

              <section aria-live="polite" className="flex min-h-0 flex-col overflow-hidden p-6 md:p-8">
                {current && (
                  <>
                    <div className="flex items-center justify-between">
                      <h3 className="flex items-center gap-2.5 font-semibold">
                        <i className="size-2.5 rounded-full" style={{ background: current.color }} />
                        {title}
                      </h3>
                      <span className="rounded-full bg-muted px-2.5 py-0.5 text-xs font-medium text-muted-foreground">
                        {current.names.length} 人
                      </span>
                    </div>
                    {current.names.length ? (
                      <ul className="scrollbar-thin overscroll-contain mt-5 grid min-h-0 grid-cols-2 content-start gap-2 overflow-auto pr-1 sm:grid-cols-3">
                        {current.names.map((name) => (
                          <li
                            key={name}
                            className="flex items-center gap-2.5 rounded-xl border border-muted px-2.5 py-2 text-sm"
                          >
                            <Avatar name={name} className="size-7 text-[11px]" />
                            <span className="truncate">{name}</span>
                          </li>
                        ))}
                      </ul>
                    ) : (
                      <p className="mt-10 text-center text-sm text-muted-foreground">暂无学生</p>
                    )}
                  </>
                )}
              </section>
            </div>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
