import { useEffect, useRef, useState } from 'react'
import { Check, Minus, Plus, X } from 'lucide-react'

type TouchKind = 'choice' | 'multi_choice' | 'true_false' | 'subjective'

interface AnswerRow {
  readonly choice: string | null
  readonly multi: readonly string[]
  readonly trueFalse: boolean | null
}

interface BoardPreparedDraft {
  readonly kind: TouchKind | 'number' | 'expression'
  readonly source: 'bank' | 'screenshot' | 'teacher' | 'ai_variant'
  readonly problemId: string
  readonly printedNumber?: number
  readonly problemType: 'choice' | 'fill' | 'solve'
  readonly stem: string
  readonly options: readonly { readonly key: string; readonly text: string }[]
  readonly figureUrls: readonly string[]
  readonly kp: readonly string[]
  readonly difficulty: number
  readonly aiGenerated: boolean
  readonly key: Record<string, unknown>
}

interface BoardPreparedSet {
  readonly drafts: readonly BoardPreparedDraft[]
  readonly allowChange: boolean
  readonly timerSeconds: number | null
}

interface BoardViewSnapshot {
  readonly preparation?: {
    readonly activeId: string
    readonly folders: readonly { readonly id: string; readonly revision?: number }[]
  }
  readonly prepared?: BoardPreparedSet
}

interface HostBoardApi {
  readonly getView: () => Promise<BoardViewSnapshot>
  readonly command: (cmd: Record<string, unknown>) => Promise<{ readonly ok: boolean; readonly error?: string }>
  readonly captureScreen: (quick?: boolean, batch?: boolean) => Promise<{ readonly ok: boolean; readonly error?: string }>
}

export function hostBoard(): HostBoardApi | undefined {
  return (window as unknown as { board?: HostBoardApi }).board
}

const MAX_ITEMS = 100
const OPTION_KEYS = ['a', 'b', 'c', 'd', 'e', 'f'] as const
const KINDS: readonly { readonly value: TouchKind; readonly label: string }[] = [
  { value: 'choice', label: '单选' },
  { value: 'multi_choice', label: '多选' },
  { value: 'true_false', label: '判断' },
  { value: 'subjective', label: '主观题' },
]
const EMPTY_ROW: AnswerRow = { choice: null, multi: [], trueFalse: null }

function resizeRows(rows: readonly AnswerRow[], count: number): AnswerRow[] {
  if (rows.length === count) return [...rows]
  if (rows.length > count) return rows.slice(0, count)
  return [...rows, ...Array.from({ length: count - rows.length }, () => EMPTY_ROW)]
}

function buildKey(kind: TouchKind, row: AnswerRow, distributionOnly: boolean): Record<string, unknown> | null {
  if (distributionOnly || kind === 'subjective') {
    return { kind: 'none', answerLabel: '', keyStatus: 'unconfirmed' }
  }
  if (kind === 'choice') {
    if (!row.choice) return null
    return { kind: 'choice', option: row.choice, answerLabel: row.choice.toUpperCase(), keyStatus: 'teacher_confirmed' }
  }
  if (kind === 'multi_choice') {
    if (!row.multi.length) return null
    const sorted = [...row.multi].sort()
    return {
      kind: 'multi_choice',
      options: sorted,
      answerLabel: sorted.join('、').toUpperCase(),
      keyStatus: 'teacher_confirmed',
    }
  }
  if (row.trueFalse === null) return null
  return {
    kind: 'true_false',
    value: row.trueFalse,
    answerLabel: row.trueFalse ? '对' : '错',
    keyStatus: 'teacher_confirmed',
  }
}

interface Props {
  readonly open: boolean
  readonly onClose: () => void
  readonly onSaved: (count: number) => void
  readonly onError: (message: string) => void
}

export default function PaperExerciseDialog({ open, onClose, onSaved, onError }: Props) {
  const ref = useRef<HTMLDialogElement>(null)
  const [kind, setKind] = useState<TouchKind>('choice')
  const [count, setCount] = useState(1)
  const [optionCount, setOptionCount] = useState(4)
  const [distributionOnly, setDistributionOnly] = useState(false)
  const [rows, setRows] = useState<AnswerRow[]>([EMPTY_ROW])
  const [room, setRoom] = useState(20)
  const [startNumber, setStartNumber] = useState(1)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    const dialog = ref.current
    if (!dialog) return
    if (open) {
      setKind('choice')
      setCount(1)
      setOptionCount(4)
      setDistributionOnly(false)
      setRows([EMPTY_ROW])
      setBusy(false)
      if (!dialog.open) dialog.showModal()
      void hostBoard()
        ?.getView()
        .then((view) => {
          const existing = view.prepared?.drafts.length ?? 0
          setStartNumber(existing + 1)
          setRoom(Math.max(0, MAX_ITEMS - existing))
        })
    } else if (dialog.open) {
      dialog.close()
    }
  }, [open])

  const maxCount = Math.max(1, Math.min(20, room || 1))
  const clampedCount = Math.max(1, Math.min(count, maxCount))
  const activeRows = resizeRows(rows, clampedCount)
  const hasOptions = kind === 'choice' || kind === 'multi_choice'
  const needsAnswer = kind !== 'subjective' && !distributionOnly
  const quickCounts = [1, 2, 3, 4, 5, 6].filter((n) => n <= maxCount)
  const optionKeys = OPTION_KEYS.slice(0, optionCount)

  const keys = activeRows.map((row) => buildKey(kind, row, distributionOnly))
  const canSubmit = !busy && room > 0 && keys.every((item) => item !== null)

  const changeCount = (next: number) => {
    const clamped = Math.max(1, Math.min(maxCount, next))
    setCount(clamped)
    setRows((prev) => resizeRows(prev, clamped))
  }

  const updateRow = (index: number, patch: Partial<AnswerRow>) => {
    setRows((prev) => resizeRows(prev, clampedCount).map((row, i) => (i === index ? { ...row, ...patch } : row)))
  }

  const toggleMulti = (index: number, key: string) => {
    const current = activeRows[index]?.multi ?? []
    const next = current.includes(key) ? current.filter((item) => item !== key) : [...current, key]
    updateRow(index, { multi: next })
  }

  const submit = async () => {
    if (!canSubmit) return
    const api = hostBoard()
    if (!api) {
      onError('无题练习需在课堂大屏客户端中使用')
      return
    }
    setBusy(true)
    try {
      const view = await api.getView()
      const folderId = view.preparation?.activeId
      const prepared: BoardPreparedSet = view.prepared ?? { drafts: [], allowChange: true, timerSeconds: null }
      if (!folderId) {
        onError('等待云端题组加载后再添加')
        return
      }
      const revision = view.preparation?.folders.find((f) => f.id === folderId)?.revision
      const baseIndex = prepared.drafts.length + 1
      const drafts: BoardPreparedDraft[] = activeRows.map((row, index) => ({
        kind,
        source: 'teacher',
        problemId: `paper-${crypto.randomUUID()}`,
        printedNumber: baseIndex + index,
        problemType: hasOptions ? 'choice' : kind === 'subjective' ? 'solve' : 'fill',
        stem: '请对照线下题目作答',
        options: hasOptions ? optionKeys.map((key) => ({ key, text: '' })) : [],
        figureUrls: [],
        kp: [],
        difficulty: 2,
        aiGenerated: false,
        key: buildKey(kind, row, distributionOnly)!,
      }))
      const result = await api.command({
        c: 'prepared.save',
        folderId,
        ...(revision === undefined ? {} : { revision }),
        value: { ...prepared, drafts: [...prepared.drafts, ...drafts] },
      })
      if (!result.ok) {
        onError(result.error ?? '保存题目失败，请重试')
        return
      }
      onSaved(drafts.length)
    } catch (error) {
      onError(error instanceof Error ? error.message : '保存题目失败，请重试')
    } finally {
      setBusy(false)
    }
  }

  return (
    <dialog
      ref={ref}
      aria-labelledby="paper-exercise-title"
      onCancel={(e) => {
        e.preventDefault()
        if (!busy) onClose()
      }}
      onClick={(e) => {
        if (e.target === ref.current && !busy) onClose()
      }}
      className="m-auto w-[min(720px,calc(100vw-32px))] max-h-[86vh] overflow-hidden rounded-[28px] border border-line bg-paper p-0 text-ink shadow-pop"
    >
      <div className="flex max-h-[86vh] flex-col">
        <div className="flex items-center justify-between border-b border-line bg-white px-6 py-4">
          <h2 id="paper-exercise-title" className="font-serif text-[22px] font-semibold">
            无题练习
          </h2>
          <button
            type="button"
            aria-label="关闭无题练习"
            disabled={busy}
            onClick={onClose}
            className="grid size-9 place-items-center rounded-full text-muted transition hover:bg-line-2 hover:text-ink"
          >
            <X className="size-4" />
          </button>
        </div>

        <div className="scrollbar-thin flex-1 space-y-5 overflow-y-auto px-6 py-5">
          <div className="flex flex-wrap items-center gap-3">
            <span className="text-sm font-semibold text-ink-2">题型</span>
            <div role="radiogroup" aria-label="题型" className="flex flex-wrap gap-2">
              {KINDS.map((item) => {
                const active = item.value === kind
                return (
                  <button
                    key={item.value}
                    type="button"
                    role="radio"
                    aria-checked={active}
                    onClick={() => {
                      setKind(item.value)
                      setRows(Array.from({ length: clampedCount }, () => EMPTY_ROW))
                    }}
                    className={`h-10 rounded-xl border px-4 text-sm font-medium transition ${
                      active
                        ? 'border-accent bg-accent text-white shadow-sm'
                        : 'border-line bg-white text-ink-2 hover:border-ink-2/30 hover:text-ink'
                    }`}
                  >
                    {item.label}
                  </button>
                )
              })}
            </div>
          </div>

          <div className="space-y-5 rounded-[22px] border border-line bg-white p-5">
            <div className="grid gap-5 md:grid-cols-2">
              <div className="space-y-2.5">
                <div className="text-sm font-semibold text-ink-2">题数</div>
                <div className="flex flex-wrap items-center gap-2">
                  <div role="radiogroup" aria-label="题数" className="flex flex-wrap gap-1.5">
                    {quickCounts.map((n) => {
                      const active = n === clampedCount
                      return (
                        <button
                          key={n}
                          type="button"
                          role="radio"
                          aria-checked={active}
                          onClick={() => changeCount(n)}
                          className={`grid h-10 min-w-10 place-items-center rounded-xl border px-3 text-sm font-medium tabular-nums transition ${
                            active
                              ? 'border-accent bg-accent text-white'
                              : 'border-line bg-canvas text-ink-2 hover:border-ink-2/30'
                          }`}
                        >
                          {n}
                        </button>
                      )
                    })}
                  </div>
                  <div className="inline-flex items-center gap-1.5" role="group" aria-label="微调题数">
                    <button
                      type="button"
                      aria-label="减少一题"
                      disabled={clampedCount <= 1}
                      onClick={() => changeCount(clampedCount - 1)}
                      className="grid size-10 place-items-center rounded-xl border border-line bg-canvas text-ink-2 transition hover:border-ink-2/30 disabled:opacity-40"
                    >
                      <Minus className="size-4" />
                    </button>
                    <span className="min-w-12 text-center text-sm font-semibold tabular-nums">{clampedCount} 题</span>
                    <button
                      type="button"
                      aria-label="增加一题"
                      disabled={clampedCount >= maxCount}
                      onClick={() => changeCount(clampedCount + 1)}
                      className="grid size-10 place-items-center rounded-xl border border-line bg-canvas text-ink-2 transition hover:border-ink-2/30 disabled:opacity-40"
                    >
                      <Plus className="size-4" />
                    </button>
                  </div>
                </div>
              </div>

              {hasOptions && (
                <div className="space-y-2.5">
                  <div className="text-sm font-semibold text-ink-2">选项数</div>
                  <div role="radiogroup" aria-label="选项数" className="flex flex-wrap gap-1.5">
                    {[2, 3, 4, 5, 6].map((n) => {
                      const active = n === optionCount
                      return (
                        <button
                          key={n}
                          type="button"
                          role="radio"
                          aria-checked={active}
                          onClick={() => {
                            setOptionCount(n)
                            setRows(Array.from({ length: clampedCount }, () => EMPTY_ROW))
                          }}
                          className={`grid h-10 min-w-10 place-items-center rounded-xl border px-3 text-sm font-medium tabular-nums transition ${
                            active
                              ? 'border-accent bg-accent text-white'
                              : 'border-line bg-canvas text-ink-2 hover:border-ink-2/30'
                          }`}
                        >
                          {n}
                        </button>
                      )
                    })}
                  </div>
                </div>
              )}
            </div>

            {kind === 'subjective' ? (
              <div className="rounded-2xl bg-canvas py-6 text-center text-sm text-muted">
                将添加 {clampedCount} 道主观题，无需预设答案，学生可直接作答
              </div>
            ) : (
              <div className="space-y-3 border-t border-line pt-4">
                <div className="flex items-center justify-between gap-3">
                  <span className="text-sm font-semibold text-ink-2">答案</span>
                  <button
                    type="button"
                    role="checkbox"
                    aria-checked={distributionOnly}
                    onClick={() => setDistributionOnly((prev) => !prev)}
                    className="inline-flex items-center gap-2 text-sm text-ink-2 hover:text-ink"
                  >
                    <span
                      className={`grid size-5 place-items-center rounded-md border transition ${
                        distributionOnly ? 'border-accent bg-accent text-white' : 'border-faint bg-white'
                      }`}
                    >
                      {distributionOnly && <Check className="size-3.5" strokeWidth={3} />}
                    </span>
                    只看分布
                  </button>
                </div>

                {needsAnswer ? (
                  <div className="scrollbar-thin max-h-60 space-y-2.5 overflow-y-auto pr-1" role="group" aria-label="逐题选择答案">
                    {activeRows.map((row, index) => {
                      const label = `第 ${startNumber + index} 题`
                      return (
                        <div key={index} className="flex flex-wrap items-center justify-between gap-3 rounded-xl bg-canvas px-3.5 py-2.5">
                          <span className="text-sm font-semibold text-muted tabular-nums">{label}</span>
                          {kind === 'choice' && (
                            <div role="radiogroup" aria-label={`${label}答案`} className="flex flex-wrap gap-1.5">
                              {optionKeys.map((key) => {
                                const active = row.choice === key
                                return (
                                  <button
                                    key={key}
                                    type="button"
                                    role="radio"
                                    aria-checked={active}
                                    onClick={() => updateRow(index, { choice: key })}
                                    className={`grid h-9 min-w-10 place-items-center rounded-lg border px-2.5 text-sm font-semibold transition ${
                                      active
                                        ? 'border-accent bg-accent text-white'
                                        : 'border-line bg-white text-ink-2 hover:border-ink-2/30'
                                    }`}
                                  >
                                    {key.toUpperCase()}
                                  </button>
                                )
                              })}
                            </div>
                          )}
                          {kind === 'multi_choice' && (
                            <div role="group" aria-label={`${label}答案`} className="flex flex-wrap gap-1.5">
                              {optionKeys.map((key) => {
                                const active = row.multi.includes(key)
                                return (
                                  <button
                                    key={key}
                                    type="button"
                                    aria-pressed={active}
                                    onClick={() => toggleMulti(index, key)}
                                    className={`grid h-9 min-w-10 place-items-center rounded-lg border px-2.5 text-sm font-semibold transition ${
                                      active
                                        ? 'border-accent bg-accent text-white'
                                        : 'border-line bg-white text-ink-2 hover:border-ink-2/30'
                                    }`}
                                  >
                                    {key.toUpperCase()}
                                  </button>
                                )
                              })}
                            </div>
                          )}
                          {kind === 'true_false' && (
                            <div role="radiogroup" aria-label={`${label}答案`} className="flex gap-2">
                              {[
                                { value: true, label: '对' },
                                { value: false, label: '错' },
                              ].map((opt) => {
                                const active = row.trueFalse === opt.value
                                return (
                                  <button
                                    key={opt.label}
                                    type="button"
                                    role="radio"
                                    aria-checked={active}
                                    onClick={() => updateRow(index, { trueFalse: opt.value })}
                                    className={`grid h-9 min-w-14 place-items-center rounded-lg border px-3 text-sm font-semibold transition ${
                                      active
                                        ? 'border-accent bg-accent text-white'
                                        : 'border-line bg-white text-ink-2 hover:border-ink-2/30'
                                    }`}
                                  >
                                    {opt.label}
                                  </button>
                                )
                              })}
                            </div>
                          )}
                        </div>
                      )
                    })}
                  </div>
                ) : (
                  <div className="rounded-2xl bg-canvas py-6 text-center text-sm text-muted">
                    将添加 {clampedCount} 道只看分布题
                  </div>
                )}
              </div>
            )}
          </div>
        </div>

        <div className="flex items-center justify-end gap-2.5 border-t border-line bg-white px-6 py-4">
          <button
            type="button"
            disabled={busy}
            onClick={onClose}
            className="h-10 rounded-full border border-line bg-white px-5 text-sm font-medium text-ink-2 transition hover:bg-line-2 hover:text-ink"
          >
            取消
          </button>
          <button
            type="button"
            disabled={!canSubmit}
            onClick={() => void submit()}
            className="h-10 rounded-full bg-accent px-5 text-sm font-semibold text-white transition hover:brightness-110 disabled:cursor-not-allowed disabled:opacity-45"
          >
            {room <= 0 ? '题组已满' : `添加 ${clampedCount} 题`}
          </button>
        </div>
      </div>
    </dialog>
  )
}
