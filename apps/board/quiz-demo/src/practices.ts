export type Module = 'quiz' | 'interactive'

export const moduleMeta: Record<Module, { label: string }> = {
  quiz: { label: '随堂测练' },
  interactive: { label: '互动答题' },
}

export interface Practice {
  id: string
  module: Module
  title: string
  subject: string
  time: string
  /** Question ids (indexes into allQuestions) in practice order. */
  questionIds: number[]
  /** Question ids that already have answer data. */
  answered: number[]
  /** AI-graded question ids whose grading has finished. */
  graded: number[]
}

/** One live answering session at a time: a classroom has one board and one class. */
export interface Session {
  practiceId: string
  questionIds: number[]
  /** 'all' = whole practice; 'part' = one or several chosen questions. */
  scope: 'all' | 'part'
  startedAt: number
  /** student name -> seconds after start */
  submitted: Record<string, number>
}

export type PracticeStatus = 'live' | 'answered' | 'unanswered'

export const statusMeta: Record<PracticeStatus, { label: string; tone: string }> = {
  live: { label: '作答中', tone: 'bg-accent text-white' },
  answered: { label: '已答', tone: 'bg-correct-soft text-correct' },
  unanswered: { label: '未答', tone: 'bg-line-2 text-muted' },
}

export function statusOf(p: Practice, session: Session | null): PracticeStatus {
  if (session?.practiceId === p.id) return 'live'
  return p.answered.length ? 'answered' : 'unanswered'
}

/**
 * AI grading is tracked per practice: of the answered AI questions, how many are done.
 * 'none' means nothing to grade (no AI question has been answered yet).
 */
export function aiProgress(p: Practice, isAi: (id: number) => boolean) {
  const ids = p.answered.filter(isAi)
  const done = ids.filter((id) => p.graded.includes(id)).length
  return { total: ids.length, done, state: !ids.length ? ('none' as const) : done < ids.length ? ('grading' as const) : ('done' as const) }
}

/** Answered ids in practice order plus their display numbers. */
export function answeredInOrder(p: Practice) {
  const ids: number[] = []
  const nos: number[] = []
  p.questionIds.forEach((id, k) => {
    if (p.answered.includes(id)) {
      ids.push(id)
      nos.push(k + 1)
    }
  })
  return { ids, nos }
}

export const subjects = ['全部', '语文', '数学', '英语']

const all = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

export const initialPractices: Practice[] = [
  { id: 'q1', module: 'quiz', title: '个性化练习测试', subject: '语文', time: '2026-12-02 11:16', questionIds: all, answered: [], graded: [] },
  // Answered, AI grading still running on two of three AI questions.
  { id: 'q2', module: 'quiz', title: '随堂测练 · 名著阅读', subject: '语文', time: '2026-11-30 15:41', questionIds: all, answered: all, graded: [4] },
  { id: 'q3', module: 'quiz', title: '随堂测练', subject: '语文', time: '2026-11-30 13:08', questionIds: [1, 2, 3, 4, 5, 6], answered: [], graded: [] },
  { id: 'q4', module: 'quiz', title: '一元二次方程 · 课堂检测', subject: '数学', time: '2026-11-28 09:20', questionIds: [0, 1, 2, 3, 4, 5, 6, 7], answered: [0, 1, 2, 3, 4, 5, 6, 7], graded: [0, 4, 5] },
  { id: 'i1', module: 'interactive', title: '《红岩》人物互动问答', subject: '语文', time: '2026-12-03 10:05', questionIds: [0, 1, 2, 4, 5, 9], answered: [], graded: [] },
  { id: 'i2', module: 'interactive', title: '古诗文积累 · 课堂互动', subject: '语文', time: '2026-12-01 14:30', questionIds: [3, 4, 5, 6, 7], answered: [3, 5], graded: [] },
  { id: 'i3', module: 'interactive', title: '阅读理解 · 词语赏析', subject: '语文', time: '2026-11-29 09:50', questionIds: [6, 8, 2, 1], answered: [6, 8, 2, 1], graded: [] },
  { id: 'i4', module: 'interactive', title: 'Unit 5 课堂互动', subject: '英语', time: '2026-11-26 11:00', questionIds: [1, 2, 3], answered: [], graded: [] },
]

/** [1,2,3,5] -> "1–3、5" */
export function rangeLabel(nos: number[]) {
  const sorted = [...nos].sort((a, b) => a - b)
  const out: string[] = []
  for (let i = 0; i < sorted.length; ) {
    let j = i
    while (j + 1 < sorted.length && sorted[j + 1] === sorted[j] + 1) j++
    out.push(j - i >= 2 ? `${sorted[i]}–${sorted[j]}` : sorted.slice(i, j + 1).join('、'))
    i = j + 1
  }
  return out.join('、')
}

export function sessionLabel(p: Practice, s: Pick<Session, 'scope' | 'questionIds'>) {
  if (s.scope === 'all') return '整份练习'
  return `第 ${rangeLabel(s.questionIds.map((id) => p.questionIds.indexOf(id) + 1))} 题`
}
