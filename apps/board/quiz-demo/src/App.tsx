import { useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { BarChart3, FileText, Radio, ScanLine } from 'lucide-react'
import {
  N,
  countFor,
  createFixture,
  isAiQuestion,
  isSubjective,
  makeDetailBuckets,
  percentage,
  submissionsFor,
  unregisterQuestion,
} from './data'
import {
  type Module,
  type Practice,
  type Session,
  aiProgress,
  answeredInOrder,
  rangeLabel,
  sessionLabel,
  initialPractices,
  statusMeta,
  statusOf,
  subjects,
} from './practices'
import Header, { type Mode } from './components/Header'
import Overview from './components/Overview'
import QuestionsView, { type GalleryInfo } from './components/QuestionsView'
import StudentView from './components/StudentView'
import GroupView from './components/GroupView'
import DetailDialog from './components/DetailDialog'
import PracticeList, { FilterSelect, ListHero, PreviewDialog, SessionBanner, type Summary } from './components/PracticeList'
import PracticeDetail, { type QuestionResult } from './components/PracticeDetail'
import LiveSession from './components/LiveSession'
import ScoreDialog, { type ScoreTarget } from './components/ScoreDialog'
import ConfirmDialog, { type ConfirmConfig } from './components/ConfirmDialog'
import PaperExerciseDialog, { hostBoard } from './components/PaperExerciseDialog'
import AnswerGallery from './components/AnswerGallery'
import type { Orientation } from './components/ImageViewer'

type Page = 'list' | 'pick' | 'live' | 'report'
type Tool = 'back' | 'min' | 'close'

const pageTitle: Record<Page, string> = { list: '练习列表', pick: '选题练习', live: '课堂作答', report: '练习报告' }
const roster = createFixture([0]).students.map((s) => s.name)
const fixtureFor = (p: Practice) => {
  const { ids, nos } = answeredInOrder(p)
  return createFixture(ids, nos, p.graded)
}
const EMPTY = createFixture([])
const answerKey = (pid: string, qid: number, name: string) => `${pid}:${qid}:${name}`

const lockedModule: Module | null = (() => {
  const value = new URLSearchParams(window.location.search).get('module')
  return value === 'quiz' || value === 'interactive' ? value : null
})()

export default function App() {
  // ---- navigation ----
  const [page, setPage] = useState<Page>('list')
  const [module, setModule] = useState<Module>(lockedModule ?? 'quiz')
  const [currentId, setCurrentId] = useState<string | null>(null)
  const [liveReturn, setLiveReturn] = useState<Page>('list')
  const [reportReturn, setReportReturn] = useState<'list' | 'pick'>('list')
  const [focusQ, setFocusQ] = useState<number | null>(null)
  const mainRef = useRef<HTMLElement>(null)
  const listScroll = useRef(0)

  // ---- domain ----
  const [practices, setPractices] = useState(initialPractices)
  const [session, setSession] = useState<Session | null>(null)
  const [views, setViews] = useState<Record<string, Orientation>>({})
  const [excellent, setExcellent] = useState<Set<string>>(new Set())
  const [scores, setScores] = useState<Record<string, number>>({})

  // ---- UI ----
  const [subject, setSubject] = useState('全部')
  const [statusFilter, setStatusFilter] = useState('all')
  const [mode, setMode] = useState<Mode>('question')
  const [detail, setDetail] = useState<number | null>(null)
  const [galleryIdx, setGalleryIdx] = useState<number | null>(null)
  const [preview, setPreview] = useState<Practice | null>(null)
  const [scoreTarget, setScoreTarget] = useState<ScoreTarget | null>(null)
  const [paperOpen, setPaperOpen] = useState(false)
  const [confirm, setConfirm] = useState<ConfirmConfig | null>(null)
  const [minimized, setMinimized] = useState(false)
  const [toast, setToast] = useState<{ text: string; id: number } | null>(null)
  const scrollMemo = useRef<Record<Mode, number>>({ question: 0, student: 0, group: 0 })
  const invoker = useRef<HTMLElement | null>(null)
  const toastTimer = useRef(0)
  /** Practices whose AI grading was kicked off by a finished session and advances on its own. */
  const autoGrade = useRef(new Set<string>())

  const current = practices.find((p) => p.id === currentId) ?? null
  const sessionPractice = session ? practices.find((p) => p.id === session.practiceId) ?? null : null
  // The report is derived from the practice, so AI grading progress shows up live.
  const data = useMemo(() => (current && page === 'report' ? fixtureFor(current) : EMPTY), [current, page])
  const { questions, students } = data
  const counts = useMemo(() => questions.map((_, j) => countFor(students, j)), [questions, students])
  const buckets = useMemo(
    () => (detail === null ? [] : makeDetailBuckets(questions[detail], detail, students)),
    [detail, questions, students],
  )

  const notify = (text: string) => {
    window.clearTimeout(toastTimer.current)
    setToast({ text, id: Date.now() })
    toastTimer.current = window.setTimeout(() => setToast(null), 2600)
  }

  // Simulated hand-ins while a session is live, even when the teacher is on another page.
  useEffect(() => {
    if (!session) return
    const id = window.setInterval(() => {
      setSession((s) => {
        if (!s) return s
        const left = roster.filter((n) => !(n in s.submitted))
        if (!left.length) return s
        const next = { ...s.submitted }
        const t = Math.floor((Date.now() - s.startedAt) / 1000)
        for (let i = Math.min(left.length, 1 + Math.floor(Math.random() * 3)); i > 0; i--)
          next[left.splice(Math.floor(Math.random() * left.length), 1)[0]] = t
        return { ...s, submitted: next }
      })
    }, 1300)
    return () => window.clearInterval(id)
  }, [session?.startedAt]) // eslint-disable-line react-hooks/exhaustive-deps

  // AI grading: one question at a time, so the report shows a real in-progress state.
  useEffect(() => {
    const id = window.setInterval(() => {
      if (!autoGrade.current.size) return
      const finished: string[] = []
      setPractices((list) =>
        list.map((p) => {
          if (!autoGrade.current.has(p.id)) return p
          const next = p.answered.find((q) => isAiQuestion(q) && !p.graded.includes(q))
          if (next === undefined) {
            autoGrade.current.delete(p.id)
            return p
          }
          const graded = [...p.graded, next]
          if (!p.answered.some((q) => isAiQuestion(q) && !graded.includes(q))) {
            autoGrade.current.delete(p.id)
            finished.push(p.title)
          }
          return { ...p, graded }
        }),
      )
      queueMicrotask(() => finished.forEach((t) => notify(`「${t}」AI 批改已完成`)))
    }, 4500)
    return () => window.clearInterval(id)
  }, [])

  // ---- derived summaries ----
  const summaries = useMemo(() => {
    const out: Record<string, Summary | undefined> = {}
    practices.forEach((p) => {
      if (!p.answered.length) return
      const f = fixtureFor(p)
      const c = f.questions.map((_, j) => countFor(f.students, j))
      const total = c.reduce((a, x) => a + x.correct + x.partial + x.wrong + x.blank, 0)
      out[p.id] = {
        accuracy: percentage(c.reduce((a, x) => a + x.correct, 0), total),
        submitted: f.students.filter((s) => s.results.some((r) => r !== 'blank')).length,
      }
    })
    return out
  }, [practices])

  const questionResults = useMemo(() => {
    const out: Record<number, QuestionResult> = {}
    if (!current) return out
    const f = fixtureFor(current)
    f.questions.forEach((q, j) => {
      const c = countFor(f.students, j)
      out[q.originalIndex] = {
        rate: N - c.pending ? percentage(c.correct, N - c.pending) : null,
        submitted: N - c.blank,
        pending: c.pending,
      }
    })
    return out
  }, [current])

  // ---- navigation helpers ----
  const navigate = (next: Page) => {
    if (page === 'list') listScroll.current = mainRef.current?.scrollTop ?? 0
    setPage(next)
  }
  useLayoutEffect(() => {
    mainRef.current?.scrollTo({ top: page === 'list' ? listScroll.current : 0 })
  }, [page])

  const openPick = (p: Practice) => {
    setCurrentId(p.id)
    navigate('pick')
  }

  const openReport = (p: Practice, focus: number | null = null, from: 'list' | 'pick' = page === 'pick' ? 'pick' : 'list') => {
    setCurrentId(p.id)
    setMode('question')
    scrollMemo.current = { question: 0, student: 0, group: 0 }
    setReportReturn(from)
    setFocusQ(focus)
    navigate('report')
  }

  useEffect(() => {
    if (page !== 'report' || focusQ === null) return
    const idx = questions.findIndex((q) => q.originalIndex === focusQ)
    const raf = requestAnimationFrame(() => {
      const root = mainRef.current
      const el = document.getElementById(`question-${idx}`)
      if (root && el) root.scrollTo({ top: root.scrollTop + el.getBoundingClientRect().top - root.getBoundingClientRect().top - 24 })
    })
    setFocusQ(null)
    return () => cancelAnimationFrame(raf)
  }, [page, focusQ, questions])

  const changeMode = (m: Mode) => {
    if (m === mode) return
    scrollMemo.current[mode] = mainRef.current?.scrollTop ?? 0
    setMode(m)
  }
  useLayoutEffect(() => {
    if (page === 'report') mainRef.current?.scrollTo({ top: scrollMemo.current[mode] })
  }, [mode]) // eslint-disable-line react-hooks/exhaustive-deps

  // ---- session lifecycle ----
  const scopeOf = (p: Practice, ids: number[]): Session['scope'] => (ids.length === p.questionIds.length ? 'all' : 'part')

  /** Commits a session's answers to its practice and returns the updated list. */
  const finalize = (s: Session, list: Practice[]) =>
    list.map((p) => (p.id === s.practiceId ? { ...p, answered: [...new Set([...p.answered, ...s.questionIds])] } : p))

  const launch = (p: Practice, questionIds: number[], wipeIds: number[] = []) => {
    // Data is only cleared once the new session really starts, so cancelling never loses anything.
    if (wipeIds.length) wipe(p, wipeIds)
    setSession({ practiceId: p.id, questionIds, scope: scopeOf(p, questionIds), startedAt: Date.now(), submitted: {} })
    setCurrentId(p.id)
    setLiveReturn(page === 'live' ? liveReturn : page)
    navigate('live')
  }

  /** Only one live session per classroom; a second start resolves the conflict explicitly. */
  const requestStart = (p: Practice, questionIds: number[], wipeIds: number[] = []) => {
    if (!session) return launch(p, questionIds, wipeIds)
    const same = session.practiceId === p.id && session.questionIds.join() === questionIds.join()
    if (same) return resume()
    const sp = sessionPractice!
    const done = Object.keys(session.submitted).length
    const next = { scope: scopeOf(p, questionIds), questionIds }
    setConfirm({
      title: '已有作答正在进行',
      tone: 'info',
      body: (
        <>
          「{sp.title}」{sessionLabel(sp, session)}正在作答，已提交 <b className="text-ink">{done}</b>/{roster.length} 人。
          同一时间只能进行一场作答，开始「{p.title}」{sessionLabel(p, next)}前需要先结束当前作答。
        </>
      ),
      actions: [
        { label: '取消', onClick: () => setConfirm(null) },
        {
          label: '返回当前作答',
          onClick: () => {
            setConfirm(null)
            resume()
          },
        },
        {
          label: '结束并开始新的',
          variant: 'primary',
          onClick: () => {
            setConfirm(null)
            setPractices((list) => finalize(session, list))
            notify(`「${sp.title}」已结束作答`)
            // Ending the old session answers its questions; any overlap with the new run is re-answered.
            const overlap = sp.id === p.id ? questionIds.filter((id) => session.questionIds.includes(id)) : []
            launch(p, questionIds, [...new Set([...wipeIds, ...overlap])])
          },
        },
      ],
    })
  }

  /** Start from a selection. Already-answered questions need an explicit decision. */
  const startQuestions = (p: Practice, ids: number[]) => {
    const answered = ids.filter((id) => p.answered.includes(id))
    if (!answered.length) return requestStart(p, ids)
    const fresh = ids.filter((id) => !answered.includes(id))
    const nos = (list: number[]) => rangeLabel(list.map((id) => p.questionIds.indexOf(id) + 1))
    setConfirm({
      title: `所选题目中有 ${answered.length} 道已有作答数据`,
      tone: 'danger',
      body: (
        <>
          第 {nos(answered)} 题已经作答过。重新作答会清空这些题的作答记录、上传图片与「优秀作答」标记，且
          <b className="text-wrong">无法恢复</b>。
          {fresh.length > 0 && <>你也可以只作答其余未答的第 {nos(fresh)} 题，已有数据不受影响。</>}
        </>
      ),
      actions: [
        { label: '取消', onClick: () => setConfirm(null) },
        ...(fresh.length
          ? [
              {
                label: `只作答未答的 ${fresh.length} 题`,
                variant: 'primary' as const,
                onClick: () => {
                  setConfirm(null)
                  requestStart(p, fresh)
                },
              },
            ]
          : []),
        {
          label: `清空 ${answered.length} 题并重新作答`,
          variant: 'danger' as const,
          onClick: () => {
            setConfirm(null)
            requestStart(p, ids, answered)
          },
        },
      ],
    })
  }

  const resume = () => {
    if (!session) return
    setLiveReturn(page === 'live' ? liveReturn : page)
    navigate('live')
  }

  const endSession = () => {
    if (!session) return
    const s = session
    const next = finalize(s, practices)
    setPractices(next)
    if (aiProgress(next.find((x) => x.id === s.practiceId)!, isAiQuestion).state === 'grading') autoGrade.current.add(s.practiceId)
    setSession(null)
    const p = next.find((x) => x.id === s.practiceId)!
    openReport(p, s.scope === 'part' ? s.questionIds[0] : null, liveReturn === 'pick' ? 'pick' : 'list')
    notify(s.scope === 'part' ? `${sessionLabel(p, s)}作答已结束` : '答题已结束，已生成练习报告')
  }

  // ---- clearing data ----
  const wipe = (p: Practice, qids: number[]) => {
    setPractices((list) =>
      list.map((x) =>
        x.id === p.id
          ? { ...x, answered: x.answered.filter((id) => !qids.includes(id)), graded: x.graded.filter((id) => !qids.includes(id)) }
          : x,
      ),
    )
    const prefixes = qids.map((q) => `${p.id}:${q}:`)
    const keep = (k: string) => !prefixes.some((pre) => k.startsWith(pre))
    setExcellent((prev) => new Set([...prev].filter(keep)))
    setViews((prev) => Object.fromEntries(Object.entries(prev).filter(([k]) => keep(k))))
  }

  /** qids omitted = everything answered. thenStart restarts the same questions afterwards. */
  const askClear = (p: Practice, qids?: number[], thenStart = false) => {
    const target = qids ?? p.answered
    const everything = target.length === p.answered.length
    const what = everything ? `「${p.title}」的全部作答数据` : `第 ${rangeLabel(target.map((id) => p.questionIds.indexOf(id) + 1))} 题的作答数据`
    const affected = summaries[p.id]?.submitted ?? 0
    setConfirm({
      title: thenStart ? '清空作答数据并重新作答？' : `清除${what}？`,
      tone: 'danger',
      body: (
        <>
          将删除{everything ? `${target.length} 道题、` : ''}约 <b className="text-ink">{affected}</b> 名学生的作答记录、上传图片与「优秀作答」标记，
          报告统计会同步更新，且<b className="text-wrong">无法恢复</b>。{thenStart && ' 清空后将立即开始新一轮作答。'}
        </>
      ),
      actions: [
        { label: '取消', onClick: () => setConfirm(null) },
        {
          label: thenStart ? '清空并开始' : '确认清除',
          variant: 'danger',
          onClick: () => {
            setConfirm(null)
            if (thenStart) requestStart(p, qids ?? p.questionIds, target)
            else {
              wipe(p, target)
              notify('作答数据已清除')
            }
          },
        },
      ],
    })
  }

  const openCapture = () => {
    const api = hostBoard()
    if (!api) {
      notify('截图加题需在课堂大屏客户端中使用')
      return
    }
    void api.captureScreen(true, false).then(
      (result) => {
        if (!result.ok && result.error) notify(result.error)
      },
      (error: unknown) => {
        notify(error instanceof Error ? error.message : '无法启动截图加题')
      },
    )
  }

  const removeQuestion = (p: Practice, id: number) => {
    unregisterQuestion(id)
    setPractices((list) => list.map((x) => (x.id === p.id ? { ...x, questionIds: x.questionIds.filter((q) => q !== id) } : x)))
    notify('已删除该题')
  }

  // ---- window tools ----
  const onTool = (action: Tool) => {
    const event = new CustomEvent('classroom:window-action', { detail: { action, page }, cancelable: true })
    if (!window.dispatchEvent(event)) return
    if (action === 'min') return setMinimized(true)
    if (action === 'close') return notify('关闭窗口需接入宿主应用')
    if (page === 'live') {
      navigate(liveReturn === 'live' ? 'list' : liveReturn)
      notify('作答仍在进行，可随时返回')
    } else if (page === 'report') navigate(reportReturn)
    else navigate('list')
  }

  // ---- report: demo + scoring + gallery ----
  const gradeNext = (reset = false) => {
    if (!current) return
    const nextId = current.answered.find((q) => isAiQuestion(q) && !current.graded.includes(q))
    setPractices((list) =>
      list.map((p) => {
        if (p.id !== current.id) return p
        if (reset) return { ...p, graded: [] }
        return nextId === undefined ? p : { ...p, graded: [...p.graded, nextId] }
      }),
    )
    if (!reset && nextId !== undefined) notify(`第 ${current.questionIds.indexOf(nextId) + 1} 题 AI 批改完成，统计已更新`)
  }

  const onScore = (type: 'student' | 'group') => (name: string) => {
    window.dispatchEvent(new CustomEvent('classroom:score-request', { detail: { type, name } }))
    setScoreTarget({ type, name })
  }
  const confirmScore = (delta: number, reason: string | null) => {
    if (!scoreTarget) return
    const { name } = scoreTarget
    setScores((prev) => ({ ...prev, [name]: (prev[name] ?? 0) + delta }))
    window.dispatchEvent(new CustomEvent('classroom:score', { detail: { ...scoreTarget, delta, reason } }))
    setScoreTarget(null)
    notify(`${name} ${delta > 0 ? '+' : ''}${delta} 分${reason ? ` · ${reason}` : ''}`)
  }

  const galleryInfo: GalleryInfo[] | undefined = useMemo(() => {
    if (!current) return undefined
    return questions.map((q, j) => {
      if (!isSubjective(q)) return { submissions: [], views: {}, excellent: 0 }
      const subs = submissionsFor(q, j, students)
      const v: Record<string, Orientation> = {}
      let exc = 0
      subs.forEach((s) => {
        const k = answerKey(current.id, q.originalIndex, s.name)
        if (views[k]) v[s.name] = views[k]
        if (excellent.has(k)) exc++
      })
      return { submissions: subs, views: v, excellent: exc }
    })
  }, [current, questions, students, views, excellent])

  const galleryQ = galleryIdx === null ? null : questions[galleryIdx]
  const galleryExcellent = useMemo(() => {
    if (!galleryQ || !current) return new Set<string>()
    const pre = `${current.id}:${galleryQ.originalIndex}:`
    return new Set([...excellent].filter((k) => k.startsWith(pre)).map((k) => k.slice(pre.length)))
  }, [excellent, galleryQ, current])

  // ---- render ----
  const moduleList = practices.filter((p) => p.module === module)
  const filtered = moduleList.filter(
    (p) => (subject === '全部' || p.subject === subject) && (statusFilter === 'all' || statusOf(p, session) === statusFilter),
  )
  const moduleCounts = { quiz: practices.filter((p) => p.module === 'quiz').length, interactive: practices.filter((p) => p.module === 'interactive').length }
  const banner =
    session && sessionPractice && (page === 'list' || page === 'pick') ? (
      <SessionBanner session={session} practice={sessionPractice} total={roster.length} onResume={resume} />
    ) : null

  return (
    <>
      <div className={`h-full ${minimized ? 'hidden' : ''}`}>
        {page === 'live' && session && sessionPractice ? (
          <LiveSession practice={sessionPractice} session={session} names={roster} onEnd={endSession} onTool={onTool} />
        ) : (
          <div className="flex h-full flex-col">
            <main ref={mainRef} className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
              {banner}
              {page === 'list' && (
                <>
                  <ListHero
                    module={module}
                    counts={moduleCounts}
                    showSwitcher={lockedModule === null}
                    onModule={(m) => {
                      setModule(m)
                      listScroll.current = 0
                      mainRef.current?.scrollTo({ top: 0 })
                    }}
                  />
                  <PracticeList
                    practices={filtered}
                    session={session}
                    summaries={summaries}
                    onStart={(p) => requestStart(p, p.questionIds)}
                    onPick={openPick}
                    onReport={(p) => openReport(p)}
                    onPreview={setPreview}
                    onClear={(p) => askClear(p)}
                    onRestart={(p) => askClear(p, undefined, true)}
                    onResume={resume}
                  />
                </>
              )}
              {page === 'pick' && current && (
                <PracticeDetail
                  practice={current}
                  session={session}
                  results={questionResults}
                  onStart={(ids) => startQuestions(current, ids)}
                  onClear={(ids) => askClear(current, ids)}
                  onRestart={(ids) => askClear(current, ids, true)}
                  onViewQuestion={(id) => openReport(current, id, 'pick')}
                  onReport={() => openReport(current, null, 'pick')}
                  onClearAll={() => askClear(current)}
                  onRemoveQuestion={(id) => removeQuestion(current, id)}
                  onResume={resume}
                />
              )}
              {page === 'report' && (
                <div className="mx-auto max-w-[1480px] space-y-10 px-5 pt-6 pb-16 md:px-8 md:pt-8">
                  {questions.length ? (
                    <>
                      <Overview questions={questions} students={students} counts={counts} />
                      {mode === 'question' && (
                        <QuestionsView
                          questions={questions}
                          counts={counts}
                          scrollRoot={mainRef}
                          onDetail={(i, el) => {
                            invoker.current = el
                            setDetail(i)
                          }}
                          gallery={galleryInfo}
                          onGallery={setGalleryIdx}
                        />
                      )}
                      {mode === 'student' && (
                        <StudentView students={students} questions={questions} onScore={onScore('student')} scores={scores} />
                      )}
                      {mode === 'group' && <GroupView students={students} onScore={onScore('group')} scores={scores} />}
                    </>
                  ) : (
                    <p className="py-32 text-center text-sm text-muted">暂无作答数据</p>
                  )}
                </div>
              )}
            </main>

            {page === 'list' && (
              <Header
                title={pageTitle.list}
                showBack={false}
                onTool={onTool}
                actions={
                  module === 'interactive' ? (
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={openCapture}
                        className="flex h-9 items-center gap-1.5 rounded-full bg-accent px-4 text-sm font-semibold whitespace-nowrap text-white shadow-[0_6px_16px_-6px_rgb(47_107_255/0.65)] transition hover:brightness-110"
                      >
                        <ScanLine className="size-4" />
                        截图加题
                      </button>
                      <button
                        type="button"
                        onClick={() => setPaperOpen(true)}
                        className="flex h-9 items-center gap-1.5 rounded-full border border-line bg-white px-4 text-sm font-medium whitespace-nowrap text-ink-2 transition hover:border-ink-2/30 hover:bg-line-2/50 hover:text-ink"
                      >
                        <FileText className="size-4" />
                        无题练习
                      </button>
                      <span aria-hidden="true" className="mx-1 h-5 w-px bg-line" />
                    </div>
                  ) : undefined
                }
                center={
                  <div className="flex items-center gap-3">
                    <FilterSelect label="科目" value={subject} onChange={setSubject} options={subjects.map((x) => ({ value: x, label: x }))} />
                    <FilterSelect
                      label="状态"
                      value={statusFilter}
                      onChange={setStatusFilter}
                      options={[{ value: 'all', label: '全部' }, ...Object.entries(statusMeta).map(([value, m]) => ({ value, label: m.label }))]}
                    />
                  </div>
                }
              />
            )}
            {page === 'pick' && (
              <Header
                title={pageTitle.pick}
                onTool={onTool}
                actions={
                  current?.module === 'interactive' ? (
                    <div className="flex items-center gap-2">
                      <button
                        type="button"
                        onClick={openCapture}
                        className="flex h-9 items-center gap-1.5 rounded-full bg-accent px-4 text-sm font-semibold whitespace-nowrap text-white shadow-[0_6px_16px_-6px_rgb(47_107_255/0.65)] transition hover:brightness-110"
                      >
                        <ScanLine className="size-4" />
                        截图加题
                      </button>
                      <button
                        type="button"
                        onClick={() => setPaperOpen(true)}
                        className="flex h-9 items-center gap-1.5 rounded-full border border-line bg-white px-4 text-sm font-medium whitespace-nowrap text-ink-2 transition hover:border-ink-2/30 hover:bg-line-2/50 hover:text-ink"
                      >
                        <FileText className="size-4" />
                        无题练习
                      </button>
                      <span aria-hidden="true" className="mx-1 h-5 w-px bg-line" />
                    </div>
                  ) : undefined
                }
              />
            )}
            {page === 'report' && (
              <Header
                title={pageTitle.report}
                mode={mode}
                onMode={changeMode}
                onTool={onTool}
                demo={{
                  canFinish: counts.some((c) => c.pending > 0),
                  onFinish: () => gradeNext(),
                  onReset: () => gradeNext(true),
                }}
              />
            )}
          </div>
        )}
      </div>

      <DetailDialog
        index={detail}
        question={detail === null ? undefined : questions[detail]}
        counts={detail === null ? undefined : counts[detail]}
        buckets={buckets}
        onClose={() => {
          setDetail(null)
          if (invoker.current?.isConnected) invoker.current.focus()
        }}
      />
      <ScoreDialog
        target={scoreTarget}
        current={scoreTarget ? (scores[scoreTarget.name] ?? 0) : 0}
        onClose={() => setScoreTarget(null)}
        onConfirm={confirmScore}
      />
      <PreviewDialog practice={preview} onClose={() => setPreview(null)} />
      <PaperExerciseDialog
        open={paperOpen}
        onClose={() => setPaperOpen(false)}
        onSaved={(n) => {
          setPaperOpen(false)
          notify(`已添加 ${n} 道无题练习`)
        }}
        onError={(message) => notify(message)}
      />
      <ConfirmDialog config={confirm} onClose={() => setConfirm(null)} />

      {galleryQ && current && galleryIdx !== null && !minimized && (
        <AnswerGallery
          question={galleryQ}
          submissions={galleryInfo?.[galleryIdx]?.submissions ?? []}
          views={galleryInfo?.[galleryIdx]?.views ?? {}}
          excellent={galleryExcellent}
          onView={(name, v) => setViews((prev) => ({ ...prev, [answerKey(current.id, galleryQ.originalIndex, name)]: v }))}
          onToggleExcellent={(name) => {
            const k = answerKey(current.id, galleryQ.originalIndex, name)
            const on = !excellent.has(k)
            setExcellent((prev) => {
              const next = new Set(prev)
              if (on) next.add(k)
              else next.delete(k)
              return next
            })
            window.dispatchEvent(new CustomEvent('classroom:excellent', { detail: { practiceId: current.id, questionId: galleryQ.originalIndex, name, on } }))
            notify(on ? `已将 ${name} 标为优秀作答` : `已取消 ${name} 的优秀作答`)
          }}
          onClose={() => setGalleryIdx(null)}
        />
      )}

      {minimized && (
        <button
          type="button"
          onClick={() => setMinimized(false)}
          className="animate-rise fixed right-6 bottom-6 flex items-center gap-2.5 rounded-full bg-ink py-3 pr-5 pl-4 text-sm font-medium text-white shadow-pop transition hover:bg-ink-2"
        >
          {session ? <Radio className="size-4 text-[#5ee0c4]" /> : <BarChart3 className="size-4" />}
          {session ? `作答中 · 已提交 ${Object.keys(session.submitted).length}/${roster.length}` : `恢复${pageTitle[page]}`}
        </button>
      )}

      <div role="status" aria-live="polite" className="pointer-events-none fixed inset-x-0 bottom-24 z-[60] flex justify-center">
        {toast && (
          <div key={toast.id} className="animate-rise rounded-full bg-ink px-5 py-2.5 text-sm text-white shadow-pop">
            {toast.text}
          </div>
        )}
      </div>
    </>
  )
}
