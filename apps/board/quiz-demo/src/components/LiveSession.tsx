import { useEffect, useMemo, useRef, useState } from 'react'
import { Check, Eye, EyeOff, Flag, Timer } from 'lucide-react'
import { fmtTime, getQuestion } from '../data'
import { QuestionVisual } from './QuestionVisual'
import { type Practice, type Session, sessionLabel } from '../practices'
import { useElapsed } from './PracticeList'
import Header from './Header'
import { Avatar, Chip } from './ui'

type Filter = 'all' | 'done' | 'todo'

interface Props {
  practice: Practice
  session: Session
  names: string[]
  onEnd: () => void
  onTool: (action: 'back' | 'min' | 'close') => void
}

export default function LiveSession({ practice, session, names, onEnd, onTool }: Props) {
  const elapsed = useElapsed(session.startedAt)
  const submitted = session.submitted
  const single = session.questionIds.length === 1
  const [filter, setFilter] = useState<Filter>('all')
  const [showQuestions, setShowQuestions] = useState(session.scope === 'part')
  const [confirming, setConfirming] = useState(false)
  const confirmTimer = useRef(0)

  useEffect(() => () => window.clearTimeout(confirmTimer.current), [])

  const done = Object.keys(submitted).length
  const todo = names.length - done
  const pct = Math.round((done / names.length) * 100)
  const visible = useMemo(
    () => names.filter((n) => (filter === 'all' ? true : filter === 'done' ? n in submitted : !(n in submitted))),
    [names, filter, submitted],
  )
  const questions = session.questionIds.map((id) => ({ ...getQuestion(id), no: practice.questionIds.indexOf(id) + 1 }))

  const end = () => {
    if (todo > 0 && !confirming) {
      setConfirming(true)
      window.clearTimeout(confirmTimer.current)
      confirmTimer.current = window.setTimeout(() => setConfirming(false), 3500)
      return
    }
    onEnd()
  }

  const filters: { key: Filter; label: string; n: number }[] = [
    { key: 'all', label: '全部', n: names.length },
    { key: 'done', label: '已提交', n: done },
    { key: 'todo', label: '未提交', n: todo },
  ]

  return (
    <div className="flex h-full flex-col">
      <main className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
        <div className="mx-auto max-w-[1480px] space-y-6 px-5 pt-6 pb-16 md:px-8 md:pt-8">
          <section className="relative overflow-hidden rounded-[28px] bg-ink p-6 text-white shadow-card md:p-8">
            <div
              aria-hidden="true"
              className="pointer-events-none absolute -top-40 right-10 size-[420px] rounded-full opacity-50 blur-3xl"
              style={{ background: 'radial-gradient(circle, #2f6bff 0%, transparent 65%)' }}
            />
            <div className="relative flex flex-wrap items-end justify-between gap-6">
              <div>
                <div className="flex items-center gap-2 text-xs font-medium tracking-[0.18em] text-white/55">
                  <span className="relative flex size-2">
                    <span className="absolute inset-0 animate-ping rounded-full bg-[#5ee0c4] opacity-70" />
                    <span className="relative size-2 rounded-full bg-[#5ee0c4]" />
                  </span>
                  作答进行中
                </div>
                <h1 className="mt-2 font-serif text-2xl font-semibold md:text-[28px]">{practice.title}</h1>
                <div className="mt-1.5 text-sm text-white/55">
                  {sessionLabel(practice, session)}{!single && ` · ${questions.length} 道题`}
                </div>
              </div>
              <dl className="flex flex-wrap gap-x-10 gap-y-4">
                <Big label="已提交" value={done} unit="人" accent="#5ee0c4" />
                <Big label="未提交" value={todo} unit="人" dim={todo === 0} />
                <div>
                  <dt className="flex items-center gap-1.5 text-xs text-white/55">
                    <Timer className="size-3.5" /> 作答计时
                  </dt>
                  <dd className="mt-1.5 text-[44px] leading-none font-semibold tracking-[-0.03em] tabular-nums">{fmtTime(elapsed)}</dd>
                </div>
              </dl>
            </div>
            <div className="relative mt-7">
              <div className="h-1.5 overflow-hidden rounded-full bg-white/10">
                <i className="block h-full rounded-full bg-[#5ee0c4] transition-[width] duration-700" style={{ width: `${pct}%` }} />
              </div>
            </div>
          </section>

          {showQuestions && (
            <section aria-label="题目" className="animate-rise rounded-[28px] border border-line bg-white p-5 shadow-card md:p-6">
              <div className="mb-4 flex items-baseline justify-between">
                <h2 className="font-serif text-lg font-semibold">{single ? '当前题目' : '题目'}</h2>
                {!single && <span className="text-xs text-muted">{questions.length} 道</span>}
              </div>
              {single && questions[0] ? (
                <div className="flex gap-5">
                  <span className="font-serif text-[40px] leading-none font-semibold">{String(questions[0].no).padStart(2, '0')}</span>
                  <div className="min-w-0">
                    <Chip>{questions[0].type}</Chip>
                    <div className="mt-3 text-[17px] leading-8 text-ink">
                      {questions[0].custom ? <QuestionVisual q={questions[0]} /> : questions[0].stem}
                    </div>
                    {questions[0].choices.length > 0 && (
                      <div className="mt-4 grid gap-2.5 sm:grid-cols-2">
                        {questions[0].choices.map((c) => (
                          <span key={c} className="rounded-2xl border border-line px-4 py-3 text-[15px] text-ink-2">
                            {c}
                          </span>
                        ))}
                      </div>
                    )}
                  </div>
                </div>
              ) : (
                <ol className="scrollbar-thin overscroll-contain grid max-h-[360px] gap-3 overflow-y-auto pr-1 lg:grid-cols-2">
                  {questions.map((q) => (
                    <li key={q.no} className="flex gap-3 rounded-2xl border border-line-2 p-4">
                      <span className="font-serif text-lg leading-none font-semibold text-faint">{String(q.no).padStart(2, '0')}</span>
                      <div className="min-w-0">
                        <Chip>{q.type}</Chip>
                        <div className="mt-2 line-clamp-3 text-sm leading-6 text-ink-2">
                          {q.custom ? <QuestionVisual q={q} variant="thumb" /> : q.stem}
                        </div>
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
              <div role="radiogroup" aria-label="筛选" className="flex rounded-full bg-white p-1 ring-1 ring-line ring-inset">
                {filters.map((f) => (
                  <button
                    key={f.key}
                    role="radio"
                    aria-checked={filter === f.key}
                    onClick={() => setFilter(f.key)}
                    className={`rounded-full px-4 py-1.5 text-sm font-medium transition ${
                      filter === f.key ? 'bg-ink text-white' : 'text-muted hover:text-ink'
                    }`}
                  >
                    {f.label} <span className="tabular-nums opacity-70">{f.n}</span>
                  </button>
                ))}
              </div>
            </div>

            <ul className="grid grid-cols-[repeat(auto-fill,minmax(124px,1fr))] gap-3">
              {visible.map((name) => {
                const t = submitted[name]
                const isDone = t !== undefined
                return (
                  <li
                    key={name}
                    className={`relative flex flex-col items-center rounded-[22px] border px-3 pt-5 pb-4 text-center transition-colors duration-500 ${
                      isDone ? 'border-correct/25 bg-white shadow-card' : 'border-dashed border-line bg-white/50'
                    }`}
                  >
                    <span className="relative">
                      <Avatar name={name} className={`size-14 text-base transition ${isDone ? '' : 'opacity-45 grayscale'}`} />
                      {isDone && (
                        <span className="animate-pop absolute -right-1 -bottom-1 grid size-6 place-items-center rounded-full bg-correct text-white ring-[3px] ring-white">
                          <Check className="size-3.5" strokeWidth={3} />
                        </span>
                      )}
                    </span>
                    <span className={`mt-3 text-[15px] font-medium ${isDone ? 'text-ink' : 'text-muted'}`}>{name}</span>
                    <span className={`mt-1 text-xs tabular-nums ${isDone ? 'text-correct' : 'text-faint'}`}>
                      {isDone ? `${fmtTime(t)} 提交` : (
                        <span className="inline-flex items-center gap-1">
                          作答中
                          <span className="flex gap-0.5">
                            {[0, 1, 2].map((k) => (
                              <i key={k} className="size-1 animate-pulse rounded-full bg-faint" style={{ animationDelay: `${k * 200}ms` }} />
                            ))}
                          </span>
                        </span>
                      )}
                    </span>
                  </li>
                )
              })}
            </ul>
            {!visible.length && <p className="py-16 text-center text-sm text-muted">{filter === 'todo' ? '全部学生已提交' : '暂无学生提交'}</p>}
          </section>
        </div>
      </main>

      <Header
        title="课堂作答"
        onTool={onTool}
        center={
          <button
            type="button"
            onClick={() => setShowQuestions((v) => !v)}
            aria-pressed={showQuestions}
            className="flex items-center gap-2 rounded-full border border-line bg-white px-4 py-2 text-sm font-medium text-ink-2 transition hover:border-faint hover:text-ink"
          >
            {showQuestions ? <EyeOff className="size-4" /> : <Eye className="size-4" />}
            {showQuestions ? '隐藏题目' : '显示题目'}
          </button>
        }
        actions={
          <button
            type="button"
            onClick={end}
            className={`mr-2 flex items-center gap-2 rounded-full py-2 pr-5 pl-4 text-sm font-medium text-white transition ${
              confirming ? 'bg-wrong hover:brightness-110' : 'bg-accent shadow-[0_6px_16px_-6px_rgb(47_107_255/0.7)] hover:brightness-110'
            }`}
          >
            <Flag className="size-4" />
            {confirming ? `仍有 ${todo} 人未提交，确认结束` : '结束答题'}
          </button>
        }
      />
    </div>
  )
}

function Big({ label, value, unit, accent, dim }: { label: string; value: number; unit: string; accent?: string; dim?: boolean }) {
  return (
    <div>
      <dt className="text-xs text-white/55">{label}</dt>
      <dd className="mt-1.5 flex items-baseline gap-1">
        <span
          className={`text-[44px] leading-none font-semibold tracking-[-0.03em] tabular-nums ${dim ? 'text-white/30' : ''}`}
          style={accent ? { color: accent } : undefined}
        >
          {value}
        </span>
        <span className="text-sm text-white/55">{unit}</span>
      </dd>
    </div>
  )
}
