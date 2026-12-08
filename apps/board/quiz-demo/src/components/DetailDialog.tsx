import { useEffect, useRef, useState } from 'react'
import { X } from 'lucide-react'
import { type Bucket, type Counts, type Question, N, rateText } from '../data'
import { Avatar, Chip } from './ui'

interface Props {
  index: number | null
  question?: Question
  counts?: Counts
  buckets: Bucket[]
  onClose: () => void
}

export default function DetailDialog({ index, question, counts, buckets, onClose }: Props) {
  const ref = useRef<HTMLDialogElement>(null)
  const [selected, setSelected] = useState<string>('')

  useEffect(() => {
    const d = ref.current
    if (!d) return
    if (index !== null) {
      const largest = buckets.reduce((a, b) => (b.names.length > a.names.length ? b : a), buckets[0])
      setSelected(largest?.key ?? '')
      if (!d.open) d.showModal()
    } else if (d.open) d.close()
    // Only re-pick the default bucket when a different question is opened.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [index])

  const max = Math.max(1, ...buckets.map((b) => b.names.length))
  const current = buckets.find((b) => b.key === selected) ?? buckets[0]
  const title = current ? (current.key.length === 1 ? `选择 ${current.label} 的学生` : `${current.label}的学生`) : ''

  return (
    <dialog
      ref={ref}
      aria-labelledby="answer-heading"
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      className="m-auto h-[min(720px,92dvh)] w-[min(980px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-white p-0 text-ink shadow-pop backdrop:bg-transparent open:flex open:flex-col"
    >
      {question && counts && index !== null && (
        <>
          <header className="flex flex-wrap items-center justify-between gap-4 border-b border-line-2 px-6 py-5 md:px-8">
            <div className="flex items-center gap-4">
              <span className="font-serif text-3xl leading-none font-semibold">{String(question.no).padStart(2, '0')}</span>
              <div>
                <h2 id="answer-heading" className="text-lg font-semibold">
                  第 {question.no} 题答题详情
                </h2>
                <div className="mt-1 flex items-center gap-2 text-xs text-muted">
                  <Chip>{question.type}</Chip>
                  <span>
                    本题正确率 <b className="font-semibold text-ink">{rateText(counts.correct, N - counts.pending)}</b>
                  </span>
                </div>
              </div>
            </div>
            <form method="dialog">
              <button
                type="submit"
                aria-label="关闭答题详情"
                autoFocus
                className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
              >
                <X className="size-4" />
              </button>
            </form>
          </header>

          <div className="grid min-h-0 flex-1 grid-rows-[auto_minmax(0,1fr)] overflow-hidden md:grid-rows-1 md:grid-cols-[minmax(0,1.1fr)_minmax(0,1fr)]">
            <div className="flex min-h-0 flex-col border-b border-line-2 p-6 md:border-r md:border-b-0 md:p-8">
              <div className="text-xs font-semibold tracking-[0.16em] text-muted">作答分布</div>
              <div role="group" aria-label="作答分布" className="mt-8 flex h-[240px] items-stretch gap-3 md:h-auto md:min-h-0 md:flex-1 md:pb-2">
                {buckets.map((b) => {
                  const pressed = b.key === current?.key
                  return (
                    <button
                      key={b.key}
                      type="button"
                      aria-pressed={pressed}
                      aria-label={`${b.label}${b.correct ? '，正确选项' : ''}，${b.names.length} 人`}
                      onClick={() => setSelected(b.key)}
                      className={`group flex min-w-0 flex-1 flex-col items-center gap-3 rounded-2xl p-2 transition ${
                        pressed ? 'bg-line-2' : 'hover:bg-paper'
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
                          <span className="absolute -top-7 left-1/2 -translate-x-1/2 text-sm font-semibold tabular-nums text-ink">
                            {b.names.length}
                          </span>
                        </span>
                      </span>
                      <span className={`text-center text-[13px] leading-tight ${pressed ? 'font-semibold text-ink' : 'text-muted'}`}>
                        {b.label}
                        {b.correct && <small className="mt-0.5 block text-[11px] font-medium text-correct">正确</small>}
                      </span>
                    </button>
                  )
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
                    <span className="rounded-full bg-line-2 px-2.5 py-0.5 text-xs font-medium text-ink-2">
                      {current.names.length} 人
                    </span>
                  </div>
                  {current.names.length ? (
                    <ul className="scrollbar-thin overscroll-contain mt-5 grid min-h-0 grid-cols-2 content-start gap-2 overflow-auto pr-1 sm:grid-cols-3">
                      {current.names.map((name) => (
                        <li key={name} className="flex items-center gap-2.5 rounded-xl border border-line-2 px-2.5 py-2 text-sm">
                          <Avatar name={name} className="size-7 text-[11px]" />
                          {name}
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <p className="mt-10 text-center text-sm text-muted">暂无学生</p>
                  )}
                </>
              )}
            </section>
          </div>
        </>
      )}
    </dialog>
  )
}
