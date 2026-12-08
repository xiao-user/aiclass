import { useEffect, useState, type RefObject } from 'react'
import { Check, ChevronDown, ChevronRight, Images, Lightbulb, Sparkles, Star } from 'lucide-react'
import { type Counts, type Question, type Submission, N, answerLabel, percentage, rateText, statusDefs } from '../data'
import { type Orientation, OrientedImage } from './ImageViewer'
import { totalRotation } from './AnswerGallery'
import { Chip, DistributionBar } from './ui'
import { AiChip } from './PracticeList'
import { CustomChoices, QuestionVisual } from './QuestionVisual'

interface Props {
  questions: Question[]
  counts: Counts[]
  scrollRoot: RefObject<HTMLElement | null>
  onDetail: (index: number, el: HTMLButtonElement) => void
  /** Image answers per question index; only present for subjective questions. */
  gallery?: GalleryInfo[]
  onGallery?: (index: number) => void
}

export interface GalleryInfo {
  submissions: Submission[]
  views: Record<string, Orientation>
  excellent: number
}

const difficultyTone: Record<string, string> = {
  容易: 'text-correct',
  中等: 'text-partial',
  较难: 'text-wrong',
}

export default function QuestionsView({ questions, counts, scrollRoot, onDetail, gallery, onGallery }: Props) {
  const [opened, setOpened] = useState<Set<number>>(new Set())
  const [active, setActive] = useState(0)

  useEffect(() => setOpened(new Set()), [questions])

  useEffect(() => {
    const root = scrollRoot.current
    if (!root) return
    let raf = 0
    const onScroll = () => {
      cancelAnimationFrame(raf)
      raf = requestAnimationFrame(() => {
        const top = root.getBoundingClientRect().top + 140
        let idx = 0
        questions.forEach((_, i) => {
          const el = document.getElementById(`question-${i}`)
          if (el && el.getBoundingClientRect().top <= top) idx = i
        })
        setActive(idx)
      })
    }
    onScroll()
    root.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      root.removeEventListener('scroll', onScroll)
      cancelAnimationFrame(raf)
    }
  }, [questions, scrollRoot])

  const jump = (i: number) => {
    const root = scrollRoot.current
    const el = document.getElementById(`question-${i}`)
    if (!root || !el) return
    root.scrollTo({ top: root.scrollTop + el.getBoundingClientRect().top - root.getBoundingClientRect().top - 24, behavior: 'smooth' })
    el.querySelector<HTMLElement>('h3')?.focus({ preventScroll: true })
  }

  const toggle = (key: number) =>
    setOpened((prev) => {
      const next = new Set(prev)
      if (next.has(key)) next.delete(key)
      else next.add(key)
      return next
    })

  return (
    <section id="view-question" role="tabpanel" aria-labelledby="questions-title" className="grid gap-8 lg:grid-cols-[272px_minmax(0,1fr)]">
      <aside className="hidden lg:block">
        <div className="sticky top-6 rounded-[24px] border border-line bg-white p-5 shadow-card">
          <div className="flex items-baseline justify-between">
            <h2 id="questions-title" className="font-serif text-lg font-semibold">
              各题答题情况
            </h2>
            <span className="text-xs text-muted">{questions.length} 道</span>
          </div>
          <ol className="mt-4 space-y-0.5">
            {questions.map((q, i) => {
              const c = counts[i]
              const base = N - c.pending
              const r = percentage(c.correct, base)
              const isActive = i === active
              return (
                <li key={q.originalIndex}>
                  <button
                    type="button"
                    onClick={() => jump(i)}
                    aria-current={isActive ? 'true' : undefined}
                    className={`group grid w-full grid-cols-[28px_1fr_auto] items-center gap-3 rounded-xl px-2.5 py-2 text-left transition ${
                      isActive ? 'bg-ink text-white' : 'hover:bg-line-2'
                    }`}
                  >
                    <span className={`text-xs font-semibold tabular-nums ${isActive ? 'text-white/60' : 'text-faint'}`}>
                      {String(q.no).padStart(2, '0')}
                    </span>
                    <span className="min-w-0">
                      <span className="flex items-center gap-1.5 text-[13px] font-medium">
                        {q.type}
                        {c.pending > 0 && <Sparkles className={`size-3 ${isActive ? 'text-[#b7adf5]' : 'text-pending'}`} />}
                      </span>
                      <span className={`mt-1.5 block h-1 overflow-hidden rounded-full ${isActive ? 'bg-white/15' : 'bg-line-2'}`}>
                        <i
                          className="block h-full rounded-full transition-[width] duration-500"
                          style={{ width: `${base ? r : 0}%`, background: rateColor(r) }}
                        />
                      </span>
                    </span>
                    <span className="w-10 text-right text-[13px] font-semibold tabular-nums">{rateText(c.correct, base)}</span>
                  </button>
                </li>
              )
            })}
          </ol>
        </div>
      </aside>

      <div className="min-w-0">
        <h2 className="mb-5 font-serif text-2xl font-semibold lg:sr-only">各题答题情况</h2>
        <div className="space-y-5">
          {questions.map((q, i) => (
            <QuestionCard
              key={q.originalIndex}
              q={q}
              i={i}
              c={counts[i]}
              open={opened.has(q.originalIndex)}
              onToggle={() => toggle(q.originalIndex)}
              onDetail={onDetail}
              gallery={gallery?.[i]}
              onGallery={onGallery ? () => onGallery(i) : undefined}
            />
          ))}
        </div>
      </div>
    </section>
  )
}

export const rateColor = (r: number) => (r >= 80 ? 'var(--color-correct)' : r >= 60 ? 'var(--color-partial)' : 'var(--color-wrong)')

function QuestionCard({
  q,
  i,
  c,
  open,
  onToggle,
  onDetail,
  gallery,
  onGallery,
}: {
  q: Question
  i: number
  c: Counts
  open: boolean
  onToggle: () => void
  onDetail: Props['onDetail']
  gallery?: GalleryInfo
  onGallery?: () => void
}) {
  const statuses = statusDefs.filter((x) => x.key !== 'pending' || c.pending)
  const isChoice = q.type === '单选题'
  const panelId = `analysis-${i}`

  return (
    <article
      id={`question-${i}`}
      aria-labelledby={`question-heading-${i}`}
      className="overflow-hidden rounded-[28px] border border-line bg-white shadow-card"
    >
      <header className="flex flex-wrap items-start justify-between gap-x-6 gap-y-4 px-6 pt-6 md:px-8 md:pt-7">
        <h3 id={`question-heading-${i}`} tabIndex={-1} className="flex items-center gap-4 outline-none">
          <span className="font-serif text-[44px] leading-none font-semibold tracking-tight text-ink">
            <span className="sr-only">第</span>
            {String(q.no).padStart(2, '0')}
            <span className="sr-only">题</span>
          </span>
          <span className="flex flex-col gap-1.5">
            <span className="flex items-center gap-2">
              <Chip>{q.type}</Chip>
              {q.ai && <AiChip state={c.pending > 0 ? 'grading' : 'done'} done={0} total={0} />}
            </span>
            {q.difficulty && (
              <span className="text-xs text-muted">
                难度 <b className={`font-semibold ${difficultyTone[q.difficulty] ?? ''}`}>{q.difficulty}</b>
              </span>
            )}
          </span>
        </h3>
        <div className="text-right">
          <div className="text-xs text-muted">本题正确率</div>
          <div className="mt-1 text-[32px] leading-none font-semibold tracking-[-0.03em] tabular-nums">
            {rateText(c.correct, N - c.pending)}
          </div>
        </div>
      </header>

      <div className="px-6 pt-5 md:px-8">
        <DistributionBar parts={statuses.map((s) => ({ ...s, n: c[s.key] }))} />
        <div className="mt-3 flex flex-wrap gap-x-5 gap-y-1.5">
          {statuses.map((s) => (
            <span key={s.key} className={`flex items-center gap-1.5 text-[13px] ${s.key === 'pending' ? 'text-pending' : 'text-muted'}`}>
              <i className="size-2 rounded-full" style={{ background: s.color }} />
              {s.label}
              <b className={`font-semibold tabular-nums ${s.key === 'pending' ? 'text-pending' : 'text-ink'}`}>{c[s.key]}</b>
              <span className="text-faint">人</span>
            </span>
          ))}
        </div>
      </div>

      <div className="mx-6 mt-6 border-t border-line-2 md:mx-8" />

      <div className="px-6 py-6 md:px-8">
        {q.custom ? (
          <div className="text-[16px] leading-8 text-ink">
            <QuestionVisual q={q} />
          </div>
        ) : (
          <p className="text-[16px] leading-8 text-ink">{q.stem}</p>
        )}

        {q.custom && q.choices.length > 0 && <CustomChoices q={q} />}

        {!q.custom &&
          q.choices.length > 0 &&
          (isChoice ? (
            <div className="mt-5 grid gap-2.5 sm:grid-cols-2">
              {q.choices.map((choice, k) => {
                const letter = String.fromCharCode(65 + k)
                const correct = q.answer === letter
                return (
                  <div
                    key={letter}
                    className={`flex items-center gap-3 rounded-2xl border px-4 py-3 text-[15px] ${
                      correct ? 'border-correct/30 bg-correct-soft text-ink' : 'border-line text-ink-2'
                    }`}
                  >
                    <b
                      className={`grid size-7 shrink-0 place-items-center rounded-full text-xs font-semibold ${
                        correct ? 'bg-correct text-white' : 'bg-line-2 text-ink-2'
                      }`}
                    >
                      {letter}
                    </b>
                    <span className="min-w-0 flex-1">
                      {choice.replace(/^[A-Z]\.\s*/, '')}
                      {correct && <span className="sr-only">（正确选项）</span>}
                    </span>
                    {correct && <Check aria-hidden="true" className="size-4 shrink-0 text-correct" />}
                  </div>
                )
              })}
            </div>
          ) : (
            <div className="mt-4 flex flex-wrap gap-2">
              {q.choices.map((choice) => (
                <span key={choice} className="rounded-full border border-line bg-paper px-3.5 py-1.5 text-sm text-ink-2">
                  {choice}
                </span>
              ))}
            </div>
          ))}

        {gallery && gallery.submissions.length > 0 && onGallery && (
          <button
            type="button"
            onClick={onGallery}
            className="group mt-6 flex w-full items-center gap-4 rounded-2xl border border-line p-3 pr-5 text-left transition hover:border-accent/40 hover:bg-accent-soft/40"
          >
            <span className="flex -space-x-3">
              {gallery.submissions.slice(0, 5).map((sub) => (
                <span key={sub.name} className="relative h-16 w-12 overflow-hidden rounded-lg bg-line-2 ring-2 ring-white">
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
              <span className="flex items-center gap-2 font-medium text-ink">
                <Images className="size-4 text-accent" /> 全部作答
                <span className="text-sm font-normal text-muted">{gallery.submissions.length} 份图片</span>
              </span>
              {gallery.excellent > 0 && (
                <span className="mt-1 flex items-center gap-1 text-xs text-partial">
                  <Star className="size-3 fill-current" /> 优秀 {gallery.excellent}
                </span>
              )}
            </span>
            <ChevronRight className="size-5 text-faint transition group-hover:translate-x-0.5 group-hover:text-accent" />
          </button>
        )}

        <div className="mt-6 rounded-2xl bg-paper p-5 ring-1 ring-line-2 ring-inset">
          <div className="mb-2 flex items-center gap-2 text-xs font-semibold tracking-[0.12em] text-correct">
            <Check className="size-3.5" /> 参考答案
          </div>
          <p className="text-[15px] leading-7 text-ink-2">{answerLabel(q)}</p>
        </div>

        {q.analysis.length > 0 && (
          <div id={panelId} role="region" aria-label="解析" hidden={!open} className="animate-rise mt-4 space-y-4">
            {q.knowledge && (
              <div className="flex flex-wrap items-center gap-2 text-sm">
                <span className="text-xs font-semibold tracking-[0.12em] text-muted">知识点</span>
                {q.knowledge.split(/[，、]/).map((k) => (
                  <span key={k} className="rounded-full bg-line-2 px-3 py-1 text-[13px] text-ink-2">
                    {k}
                  </span>
                ))}
              </div>
            )}
            <div className="rounded-2xl border border-line p-5">
              <div className="mb-3 flex items-center gap-2 text-xs font-semibold tracking-[0.12em] text-partial">
                <Lightbulb className="size-3.5" /> 解析
              </div>
              <div className="space-y-3 text-[15px] leading-7 text-ink-2">
                {q.analysis.map((p, k) => {
                  const m = p.match(/^(示例[一二]：)(.*)$/s)
                  return (
                    <p key={k}>
                      {m ? (
                        <>
                          <strong className="font-semibold text-ink">{m[1]}</strong>
                          {m[2]}
                        </>
                      ) : (
                        p
                      )}
                    </p>
                  )
                })}
              </div>
            </div>
          </div>
        )}
      </div>

      <footer className="flex items-center justify-between gap-3 border-t border-line-2 bg-paper/60 px-6 py-3.5 md:px-8">
        {q.analysis.length > 0 ? (
          <button
            type="button"
            onClick={onToggle}
            aria-expanded={open}
            aria-controls={panelId}
            className="flex items-center gap-1.5 rounded-full px-3 py-2 text-sm font-medium text-ink-2 transition hover:bg-line-2 hover:text-ink"
          >
            {open ? '收起解析' : '展开解析'}
            <ChevronDown className={`size-4 transition ${open ? 'rotate-180' : ''}`} />
          </button>
        ) : (
          <span />
        )}
        <button
          type="button"
          aria-haspopup="dialog"
          aria-label={`查看第 ${q.no} 题答题详情`}
          onClick={(e) => onDetail(i, e.currentTarget)}
          className="group flex items-center gap-1.5 rounded-full bg-ink py-2 pr-3 pl-4 text-sm font-medium text-white transition hover:bg-ink-2"
        >
          查看答题详情
          <ChevronRight className="size-4 transition group-hover:translate-x-0.5" />
        </button>
      </footer>
    </article>
  )
}
