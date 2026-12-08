import { useState } from 'react'
import { Check, FileText, Zap } from 'lucide-react'
import { type QuestionDef, answerLabel } from '../data'

/**
 * How a question's content is shown: its text, a (cropped) shared screenshot, or a
 * placeholder pointing at the students' paper handout.
 */
export function QuestionVisual({ q, variant = 'full' }: { q: QuestionDef; variant?: 'full' | 'thumb' }) {
  if (q.source === 'screenshot' && q.image) return <ScreenshotView q={q} variant={variant} />
  if (q.custom) {
    const where = q.source === 'paper' ? (q.reference || '纸质教案') : '课堂快速题'
    const Icon = q.source === 'paper' ? FileText : Zap
    return (
      <span
        className={`inline-flex items-center gap-2.5 rounded-2xl bg-line-2 text-ink-2 ${variant === 'thumb' ? 'px-3.5 py-2 text-sm' : 'px-5 py-4 text-[17px]'}`}
      >
        <Icon className="size-4 shrink-0 text-accent" />
        {q.source === 'paper' ? (
          <span>
            对照{where}
            <b className="mx-1.5 font-semibold text-ink">题号 {q.label}</b>
          </span>
        ) : (
          <span>
            <b className="mr-1.5 font-semibold text-ink">题号 {q.label}</b>
            {q.type}
          </span>
        )}
      </span>
    )
  }
  return <>{q.stem}</>
}

function ScreenshotView({ q, variant }: { q: QuestionDef; variant: 'full' | 'thumb' }) {
  const [nat, setNat] = useState<{ w: number; h: number } | null>(null)
  const crop = q.crop ?? { x: 0, y: 0, w: 1, h: 1 }
  const ratio = nat ? (crop.w * nat.w) / (crop.h * nat.h) : 1.4
  const thumb = variant === 'thumb'
  // Thumbnails stay a fixed, compact size: a cropped question shows its own region, a shared
  // screenshot shows the top of the page.
  const wrapStyle = thumb
    ? { height: 56, width: q.crop ? Math.round(56 * Math.min(Math.max(ratio, 0.8), 3)) : 112 }
    : { aspectRatio: String(ratio) }
  const imgStyle = {
    width: `${100 / crop.w}%`,
    left: `${(-crop.x / crop.w) * 100}%`,
    top: `${(-crop.y / crop.h) * 100}%`,
    height: 'auto',
  }
  if (!thumb && !q.crop)
    return (
      <span className="inline-flex items-center gap-3">
        <img src={q.image} alt={`题号 ${q.label}`} draggable={false} className="max-h-[420px] max-w-full rounded-xl bg-line-2 ring-1 ring-line" />
        {q.label && <b className="shrink-0 self-start text-sm font-semibold text-muted">题号 {q.label}</b>}
      </span>
    )
  return (
    <span className="inline-flex items-center gap-3 align-middle">
      <span
        className={`relative block shrink-0 overflow-hidden rounded-xl bg-line-2 ring-1 ring-line ${thumb ? '' : 'max-h-[460px] w-full max-w-[760px]'}`}
        style={wrapStyle}
      >
        <img
          src={q.image}
          alt={`题号 ${q.label}`}
          draggable={false}
          onLoad={(e) => setNat({ w: e.currentTarget.naturalWidth, h: e.currentTarget.naturalHeight })}
          className="absolute max-w-none select-none"
          style={imgStyle}
        />
      </span>
      {q.label && <b className="shrink-0 text-sm font-semibold text-muted">题号 {q.label}</b>}
    </span>
  )
}

/** Option letters for questions that have no option text (the options live on the image or paper). */
export function CustomChoices({ q }: { q: QuestionDef }) {
  const letters = q.choices.map((_, i) => String.fromCharCode(65 + i))
  const judge = q.type === '判断题'
  return (
    <div className="mt-5 flex flex-wrap gap-2.5">
      {q.choices.map((choice, i) => {
        const on = q.answer.includes(letters[i])
        return (
          <span
            key={letters[i]}
            className={`flex items-center gap-2 rounded-2xl border px-4 py-2.5 text-[15px] font-medium ${
              on ? 'border-correct/30 bg-correct-soft text-ink' : 'border-line text-ink-2'
            }`}
          >
            {!judge && (
              <b className={`grid size-7 place-items-center rounded-full text-xs ${on ? 'bg-correct text-white' : 'bg-line-2'}`}>{letters[i]}</b>
            )}
            {judge && choice}
            {on && <Check aria-hidden="true" className="size-4 text-correct" />}
          </span>
        )
      })}
    </div>
  )
}

export { answerLabel }
