import { Suspense, lazy, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import { defaultDailyPracticeName, type PracticeModule } from '../../../../shared/prepared';
import { captureScreen } from '@/api';
import { RawButton, RawDialog } from '@/components/ui/primitives';
import {
  IconBarChart,
  IconBeaker,
  IconCalendarClock,
  IconCheckmark1,
  IconChevronRight,
  IconClock,
  IconClose,
  IconEye,
  IconEyeOff,
  IconFileText,
  IconFlag,
  IconListChecks,
  IconMoreHorizontal,
  IconPlay,
  IconRotateCcw,
  IconScreenCapture,
  IconSparkles,
  IconTrash,
} from '@/design/icons';
import ConfirmDialog, { type ConfirmConfig } from './ConfirmDialog';
import DetailDialog from './DetailDialog';
import GroupView from './GroupView';
import Header, { type Mode } from './Header';
import type { Orientation } from './ImageViewer';
import Overview from './Overview';
import { NEW_PRACTICE_TARGET, PaperPracticeDialog } from './PracticeDialogs';
import { QuestionVisual } from './QuestionVisual';
import QuestionsView, { type GalleryInfo } from './QuestionsView';
import ScoreDialog, { type ScoreTarget } from './ScoreDialog';
import StudentView from './StudentView';
import {
  N,
  createFixture,
  getQuestion,
  isAiQuestion,
  isSubjective,
  makeDemoDetailBuckets,
  registerQuestion,
  submissionsFor,
  unregisterQuestion,
} from './demo-data';
import {
  type DemoPractice,
  type DemoSession,
  aiProgress,
  answeredInOrder,
  initialPractices,
  moduleMeta,
  sessionLabel,
  statusMeta,
  statusOf,
  subjects,
} from './demo-practices';
import { KIND_LABEL, formatAnswerKey } from './real-adapter';
import { countFor, fmtTime, percentage, rangeLabel, rateColor } from './types';
import { ActionButton, AiChip, Avatar, Chip, FilterSelect, coverForSubject, useElapsed } from './ui';

const AnswerGallery = lazy(() => import('./AnswerGallery'));

type Page = 'list' | 'pick' | 'live' | 'report';
const pageTitle: Record<Page, string> = { list: '练习列表', pick: '选题练习', live: '课堂作答', report: '练习报告' };
const roster = createFixture([0]).students.map((s) => s.name);
const fixtureFor = (p: DemoPractice) => {
  const { ids, nos } = answeredInOrder(p);
  return createFixture(ids, nos, p.graded);
};
const EMPTY = createFixture([]);
const answerKey = (pid: string, qid: number, name: string) => `${pid}:${qid}:${name}`;

interface Summary {
  accuracy: number;
  submitted: number;
}

interface QuestionResult {
  rate: number | null;
  submitted: number;
  pending: number;
}

export default function DemoWorkspace({
  surface,
  onExitDemo,
  onHideWindow,
}: {
  surface: PracticeModule;
  onExitDemo: () => void;
  onHideWindow: () => void;
}) {
  const [page, setPage] = useState<Page>('list');
  const [currentId, setCurrentId] = useState<string | null>(null);
  const [liveReturn, setLiveReturn] = useState<Page>('list');
  const [reportReturn, setReportReturn] = useState<'list' | 'pick'>('list');
  const [focusQ, setFocusQ] = useState<number | null>(null);
  const mainRef = useRef<HTMLElement>(null);
  const listScroll = useRef(0);

  const [practices, setPractices] = useState(initialPractices);
  const [session, setSession] = useState<DemoSession | null>(null);
  const [views, setViews] = useState<Record<string, Orientation>>({});
  const [excellent, setExcellent] = useState<Set<string>>(new Set());
  const [scores, setScores] = useState<Record<string, number>>({});

  const [subject, setSubject] = useState('全部');
  const [statusFilter, setStatusFilter] = useState('all');
  const [mode, setMode] = useState<Mode>('question');
  const [detail, setDetail] = useState<number | null>(null);
  const [galleryIdx, setGalleryIdx] = useState<number | null>(null);
  const [preview, setPreview] = useState<DemoPractice | null>(null);
  const [scoreTarget, setScoreTarget] = useState<ScoreTarget | null>(null);
  const [confirm, setConfirm] = useState<ConfirmConfig | null>(null);
  const [paperOpen, setPaperOpen] = useState(false);
  const [paperDefaultTarget, setPaperDefaultTarget] = useState<string>(NEW_PRACTICE_TARGET);
  const [paperNewName, setPaperNewName] = useState('');
  const nextDemoQId = useRef(100);
  const [toastMsg, setToastMsg] = useState<{ text: string; id: number } | null>(null);
  const scrollMemo = useRef<Record<Mode, number>>({ question: 0, student: 0, group: 0 });
  const invoker = useRef<HTMLElement | null>(null);
  const toastTimer = useRef(0);
  const autoGrade = useRef(new Set<string>());

  const current = practices.find((p) => p.id === currentId) ?? null;
  const sessionPractice = session ? (practices.find((p) => p.id === session.practiceId) ?? null) : null;
  const data = useMemo(() => (current && page === 'report' ? fixtureFor(current) : EMPTY), [current, page]);
  const { questions, students } = data;
  const counts = useMemo(() => questions.map((_, j) => countFor(students, j)), [questions, students]);
  const buckets = useMemo(() => {
    const q = detail === null ? undefined : questions[detail];
    return detail === null || !q ? [] : makeDemoDetailBuckets(q, detail, students);
  }, [detail, questions, students]);

  const notify = (text: string) => {
    window.clearTimeout(toastTimer.current);
    setToastMsg({ text, id: Date.now() });
    toastTimer.current = window.setTimeout(() => setToastMsg(null), 2600);
  };

  const sessionStartedAt = session?.startedAt ?? null;
  useEffect(() => {
    if (sessionStartedAt === null) return;
    const id = window.setInterval(() => {
      setSession((s) => {
        if (!s) return s;
        const left = roster.filter((n) => !(n in s.submitted));
        if (!left.length) return s;
        const next = { ...s.submitted };
        const t = Math.floor((Date.now() - s.startedAt) / 1000);
        for (let i = Math.min(left.length, 1 + Math.floor(Math.random() * 3)); i > 0; i--) {
          const picked = left.splice(Math.floor(Math.random() * left.length), 1)[0];
          if (picked) next[picked] = t;
        }
        return { ...s, submitted: next };
      });
    }, 1300);
    return () => window.clearInterval(id);
  }, [sessionStartedAt]);

  useEffect(() => {
    const id = window.setInterval(() => {
      if (!autoGrade.current.size) return;
      const finished: string[] = [];
      setPractices((list) =>
        list.map((p) => {
          if (!autoGrade.current.has(p.id)) return p;
          const next = p.answered.find((q) => isAiQuestion(q) && !p.graded.includes(q));
          if (next === undefined) {
            autoGrade.current.delete(p.id);
            return p;
          }
          const graded = [...p.graded, next];
          if (!p.answered.some((q) => isAiQuestion(q) && !graded.includes(q))) {
            autoGrade.current.delete(p.id);
            finished.push(p.title);
          }
          return { ...p, graded };
        }),
      );
      queueMicrotask(() => finished.forEach((t) => notify(`「${t}」AI 批改已完成`)));
    }, 4500);
    return () => window.clearInterval(id);
  }, []);

  const summaries = useMemo(() => {
    const out: Record<string, Summary | undefined> = {};
    practices.forEach((p) => {
      if (!p.answered.length) return;
      const f = fixtureFor(p);
      const c = f.questions.map((_, j) => countFor(f.students, j));
      const total = c.reduce((a, x) => a + x.correct + x.partial + x.wrong + x.blank, 0);
      out[p.id] = {
        accuracy: percentage(
          c.reduce((a, x) => a + x.correct, 0),
          total,
        ),
        submitted: f.students.filter((s) => s.results.some((r) => r !== 'blank')).length,
      };
    });
    return out;
  }, [practices]);

  const questionResults = useMemo(() => {
    const out: Record<number, QuestionResult> = {};
    if (!current) return out;
    const f = fixtureFor(current);
    f.questions.forEach((q, j) => {
      const c = countFor(f.students, j);
      out[q.originalIndex] = {
        rate: N - c.pending ? percentage(c.correct, N - c.pending) : null,
        submitted: N - c.blank,
        pending: c.pending,
      };
    });
    return out;
  }, [current]);

  const navigate = (next: Page) => {
    if (page === 'list') listScroll.current = mainRef.current?.scrollTop ?? 0;
    setPage(next);
  };
  useLayoutEffect(() => {
    mainRef.current?.scrollTo({ top: page === 'list' ? listScroll.current : 0 });
  }, [page]);

  const openPick = (p: DemoPractice) => {
    setCurrentId(p.id);
    navigate('pick');
  };

  const openReport = (
    p: DemoPractice,
    focus: number | null = null,
    from: 'list' | 'pick' = page === 'pick' ? 'pick' : 'list',
  ) => {
    setCurrentId(p.id);
    setMode('question');
    scrollMemo.current = { question: 0, student: 0, group: 0 };
    setReportReturn(from);
    setFocusQ(focus);
    navigate('report');
  };

  useEffect(() => {
    if (page !== 'report' || focusQ === null) return;
    const idx = questions.findIndex((q) => q.originalIndex === focusQ);
    const raf = requestAnimationFrame(() => {
      const root = mainRef.current;
      const el = document.getElementById(`question-${idx}`);
      if (root && el)
        root.scrollTo({
          top: root.scrollTop + el.getBoundingClientRect().top - root.getBoundingClientRect().top - 24,
        });
      setFocusQ(null);
    });
    return () => cancelAnimationFrame(raf);
  }, [page, focusQ, questions]);

  const changeMode = (m: Mode) => {
    if (m === mode) return;
    scrollMemo.current[mode] = mainRef.current?.scrollTop ?? 0;
    setMode(m);
  };
  useLayoutEffect(() => {
    if (page === 'report') mainRef.current?.scrollTo({ top: scrollMemo.current[mode] });
  }, [mode, page]);

  const scopeOf = (p: DemoPractice, ids: number[]): DemoSession['scope'] =>
    ids.length === p.questionIds.length ? 'all' : 'part';

  const finalize = (s: DemoSession, list: DemoPractice[]) =>
    list.map((p) => (p.id === s.practiceId ? { ...p, answered: [...new Set([...p.answered, ...s.questionIds])] } : p));

  const wipe = (p: DemoPractice, qids: number[]) => {
    setPractices((list) =>
      list.map((x) =>
        x.id === p.id
          ? {
              ...x,
              answered: x.answered.filter((id) => !qids.includes(id)),
              graded: x.graded.filter((id) => !qids.includes(id)),
            }
          : x,
      ),
    );
    const prefixes = qids.map((q) => `${p.id}:${q}:`);
    const keep = (k: string) => !prefixes.some((pre) => k.startsWith(pre));
    setExcellent((prev) => new Set([...prev].filter(keep)));
    setViews((prev) => Object.fromEntries(Object.entries(prev).filter(([k]) => keep(k))));
  };

  const launch = (p: DemoPractice, questionIds: number[], wipeIds: number[] = []) => {
    if (wipeIds.length) wipe(p, wipeIds);
    setSession({ practiceId: p.id, questionIds, scope: scopeOf(p, questionIds), startedAt: Date.now(), submitted: {} });
    setCurrentId(p.id);
    setLiveReturn(page === 'live' ? liveReturn : page);
    navigate('live');
  };

  const resume = () => {
    if (!session) return;
    setLiveReturn(page === 'live' ? liveReturn : page);
    navigate('live');
  };

  const requestStart = (p: DemoPractice, questionIds: number[], wipeIds: number[] = []) => {
    if (!session) return launch(p, questionIds, wipeIds);
    const same = session.practiceId === p.id && session.questionIds.join() === questionIds.join();
    if (same) return resume();
    const sp = sessionPractice!;
    const done = Object.keys(session.submitted).length;
    const next = { scope: scopeOf(p, questionIds), questionIds };
    setConfirm({
      title: '已有作答正在进行',
      tone: 'info',
      body: (
        <>
          「{sp.title}」{sessionLabel(sp, session)}正在作答，已提交 <b className="text-foreground">{done}</b>/
          {roster.length} 人。同一时间只能进行一场作答，开始「{p.title}」{sessionLabel(p, next)}前需要先结束当前作答。
        </>
      ),
      actions: [
        { label: '取消', onClick: () => setConfirm(null) },
        {
          label: '返回当前作答',
          onClick: () => {
            setConfirm(null);
            resume();
          },
        },
        {
          label: '结束并开始新的',
          variant: 'primary',
          onClick: () => {
            setConfirm(null);
            setPractices((list) => finalize(session, list));
            notify(`「${sp.title}」已结束作答`);
            const overlap = sp.id === p.id ? questionIds.filter((id) => session.questionIds.includes(id)) : [];
            launch(p, questionIds, [...new Set([...wipeIds, ...overlap])]);
          },
        },
      ],
    });
  };

  const startQuestions = (p: DemoPractice, ids: number[]) => {
    const answered = ids.filter((id) => p.answered.includes(id));
    if (!answered.length) return requestStart(p, ids);
    const fresh = ids.filter((id) => !answered.includes(id));
    const nos = (list: number[]) => rangeLabel(list.map((id) => p.questionIds.indexOf(id) + 1));
    setConfirm({
      title: `所选题目中有 ${answered.length} 道已有作答数据`,
      tone: 'danger',
      body: (
        <>
          第 {nos(answered)} 题已经作答过。重新作答会清空这些题的作答记录、上传图片与「优秀作答」标记，且
          <b className="text-red-11">无法恢复</b>。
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
                  setConfirm(null);
                  requestStart(p, fresh);
                },
              },
            ]
          : []),
        {
          label: `清空 ${answered.length} 题并重新作答`,
          variant: 'danger' as const,
          onClick: () => {
            setConfirm(null);
            requestStart(p, ids, answered);
          },
        },
      ],
    });
  };

  const endSession = () => {
    if (!session) return;
    const s = session;
    const next = finalize(s, practices);
    setPractices(next);
    if (
      aiProgress(
        next.find((x) => x.id === s.practiceId)!,
        isAiQuestion,
      ).state === 'grading'
    )
      autoGrade.current.add(s.practiceId);
    setSession(null);
    const p = next.find((x) => x.id === s.practiceId)!;
    openReport(p, s.scope === 'part' ? s.questionIds[0] : null, liveReturn === 'pick' ? 'pick' : 'list');
    notify(s.scope === 'part' ? `${sessionLabel(p, s)}作答已结束` : '答题已结束，已生成练习报告');
  };

  const askClear = (p: DemoPractice, qids?: number[], thenStart = false) => {
    const target = qids ?? p.answered;
    const everything = target.length === p.answered.length;
    const what = everything
      ? `「${p.title}」的全部作答数据`
      : `第 ${rangeLabel(target.map((id) => p.questionIds.indexOf(id) + 1))} 题的作答数据`;
    const affected = summaries[p.id]?.submitted ?? 0;
    setConfirm({
      title: thenStart ? '清空作答数据并重新作答？' : `清除${what}？`,
      tone: 'danger',
      body: (
        <>
          将删除{everything ? `${target.length} 道题、` : ''}约 <b className="text-foreground">{affected}</b>{' '}
          名学生的作答记录、上传图片与「优秀作答」标记，报告统计会同步更新，且<b className="text-red-11">无法恢复</b>。
          {thenStart && ' 清空后将立即开始新一轮作答。'}
        </>
      ),
      actions: [
        { label: '取消', onClick: () => setConfirm(null) },
        {
          label: thenStart ? '清空并开始' : '确认清除',
          variant: 'danger',
          onClick: () => {
            setConfirm(null);
            if (thenStart) requestStart(p, qids ?? p.questionIds, target);
            else {
              wipe(p, target);
              notify('作答数据已清除');
            }
          },
        },
      ],
    });
  };

  const removeQuestion = (p: DemoPractice, id: number) => {
    unregisterQuestion(id);
    setPractices((list) =>
      list.map((x) => (x.id === p.id ? { ...x, questionIds: x.questionIds.filter((q) => q !== id) } : x)),
    );
    notify('已删除该题');
  };

  const onTool = (action: 'back' | 'min' | 'close') => {
    if (action === 'min' || action === 'close') {
      onHideWindow();
      return;
    }
    if (page === 'live') {
      navigate(liveReturn === 'live' ? 'list' : liveReturn);
      notify('作答仍在进行，可随时返回');
    } else if (page === 'report') navigate(reportReturn);
    else navigate('list');
  };

  const gradeNext = (reset = false) => {
    if (!current) return;
    const nextId = current.answered.find((q) => isAiQuestion(q) && !current.graded.includes(q));
    setPractices((list) =>
      list.map((p) => {
        if (p.id !== current.id) return p;
        if (reset) return { ...p, graded: [] };
        return nextId === undefined ? p : { ...p, graded: [...p.graded, nextId] };
      }),
    );
    if (!reset && nextId !== undefined)
      notify(`第 ${current.questionIds.indexOf(nextId) + 1} 题 AI 批改完成，统计已更新`);
  };

  const confirmScore = (delta: number, reason: string | null) => {
    if (!scoreTarget) return;
    const { name } = scoreTarget;
    setScores((prev) => ({ ...prev, [name]: (prev[name] ?? 0) + delta }));
    setScoreTarget(null);
    notify(`${name} ${delta > 0 ? '+' : ''}${delta} 分${reason ? ` · ${reason}` : ''}`);
  };

  const galleryInfo: GalleryInfo[] | undefined = useMemo(() => {
    if (!current) return undefined;
    return questions.map((q, j) => {
      if (!isSubjective(q)) return { submissions: [], views: {}, excellent: 0 };
      const subs = submissionsFor(q, j, students);
      const v: Record<string, Orientation> = {};
      let exc = 0;
      subs.forEach((s) => {
        const k = answerKey(current.id, q.originalIndex, s.name);
        if (views[k]) v[s.name] = views[k];
        if (excellent.has(k)) exc++;
      });
      return { submissions: subs, views: v, excellent: exc };
    });
  }, [current, questions, students, views, excellent]);

  const galleryQ = galleryIdx === null ? null : questions[galleryIdx];
  const galleryExcellent = useMemo(() => {
    if (!galleryQ || !current) return new Set<string>();
    const pre = `${current.id}:${galleryQ.originalIndex}:`;
    return new Set([...excellent].filter((k) => k.startsWith(pre)).map((k) => k.slice(pre.length)));
  }, [excellent, galleryQ, current]);

  const moduleList = practices.filter((p) => p.module === surface);
  const filtered = moduleList.filter(
    (p) =>
      (subject === '全部' || p.subject === subject) &&
      (statusFilter === 'all' || statusOf(p, session) === statusFilter),
  );

  const handleOpenDemoPaper = (fromPick = false) => {
    setPaperNewName(defaultDailyPracticeName(surface, subject === '全部' ? undefined : subject));
    setPaperDefaultTarget(fromPick && current ? current.id : NEW_PRACTICE_TARGET);
    setPaperOpen(true);
  };

  const handleAddDemoPaper = (
    drafts: readonly ItemDraftInput[],
    targetId: string,
    startImmediately: boolean,
  ): Promise<void> => {
    const newIds: number[] = [];
    for (const d of drafts) {
      const id = nextDemoQId.current++;
      const choices = d.kind === 'true_false' ? ['对', '错'] : d.options.map((o) => o.key.toUpperCase());
      registerQuestion(id, {
        type: KIND_LABEL[d.kind] ?? '单选题',
        stem: d.stem || `第 ${d.printedNumber ?? newIds.length + 1} 题`,
        choices,
        answer: formatAnswerKey(d.key),
        analysis: [],
        difficulty: '',
        knowledge: '',
        custom: true,
        source: 'paper',
        label: String(d.printedNumber ?? newIds.length + 1),
      });
      newIds.push(id);
    }

    let targetPractice: DemoPractice;
    if (targetId === NEW_PRACTICE_TARGET) {
      const now = new Date();
      const pad = (n: number) => String(n).padStart(2, '0');
      const time = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())} ${pad(now.getHours())}:${pad(now.getMinutes())}`;
      targetPractice = {
        id: `demo_${Date.now()}`,
        module: surface,
        title: paperNewName || defaultDailyPracticeName(surface),
        subject: '语文',
        time,
        questionIds: newIds,
        answered: [],
        graded: [],
      };
      setPractices((prev) => [targetPractice, ...prev]);
    } else {
      const existing = practices.find((p) => p.id === targetId);
      if (!existing) return Promise.resolve();
      targetPractice = { ...existing, questionIds: [...existing.questionIds, ...newIds] };
      setPractices((prev) => prev.map((p) => (p.id === targetId ? targetPractice : p)));
    }

    setPaperOpen(false);
    setCurrentId(targetPractice.id);
    if (startImmediately) {
      requestStart(targetPractice, newIds);
    } else {
      navigate('pick');
      notify(`已添加 ${newIds.length} 道无题练习`);
    }
    return Promise.resolve();
  };

  const demoQuickActions = (
    <div className="flex items-center gap-2">
      <RawButton
        type="button"
        onClick={() => void captureScreen(true, false)}
        className="flex h-9 shrink-0 items-center gap-1.5 rounded-full bg-primary px-4 text-sm font-semibold whitespace-nowrap text-primary-foreground shadow-accent transition hover:brightness-110"
      >
        <IconScreenCapture className="size-4" />
        截图加题
      </RawButton>
      <RawButton
        type="button"
        onClick={() => handleOpenDemoPaper(page === 'pick')}
        className="flex h-9 shrink-0 items-center gap-1.5 rounded-full border border-border bg-card px-4 text-sm font-medium whitespace-nowrap text-muted-foreground transition hover:border-slate-10 hover:bg-muted/50 hover:text-foreground"
      >
        <IconFileText className="size-4" />
        无题练习
      </RawButton>
      <span aria-hidden="true" className="mx-1 h-5 w-px bg-border" />
    </div>
  );

  const exitPill = (
    <RawButton
      type="button"
      onClick={onExitDemo}
      className="mr-1 flex h-9 shrink-0 items-center gap-1.5 rounded-full border border-dashed border-violet-11/60 bg-violet-3 px-3.5 text-xs font-semibold whitespace-nowrap text-violet-11 transition hover:brightness-95"
    >
      <IconBeaker className="size-3.5" />
      演示模式 · 退出
    </RawButton>
  );

  return (
    <div className="h-full bg-background text-foreground">
      {page === 'live' && session && sessionPractice ? (
        <DemoLiveSession
          practice={sessionPractice}
          session={session}
          names={roster}
          onEnd={endSession}
          onTool={onTool}
        />
      ) : (
        <div className="flex h-full flex-col">
          <main ref={mainRef} className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
            {session && sessionPractice && (page === 'list' || page === 'pick') && (
              <DemoSessionBanner session={session} practice={sessionPractice} total={roster.length} onResume={resume} />
            )}

            {page === 'list' && (
              <>
                <div className="mx-auto flex max-w-[1180px] flex-wrap items-end justify-between gap-6 px-5 pt-8 md:px-8 md:pt-12">
                  <div className="flex items-center gap-3">
                    <h1 className="font-serif text-[34px] leading-tight font-semibold md:text-[40px]">
                      {moduleMeta[surface].label}
                    </h1>
                    <span className="rounded-full bg-violet-3 px-3 py-1 text-xs font-semibold text-violet-11">
                      只读演示数据
                    </span>
                  </div>
                </div>
                <div className="mx-auto max-w-[1180px] px-5 pt-6 pb-16 md:px-8 md:pt-8">
                  {filtered.length ? (
                    <ul className="space-y-3">
                      {filtered.map((p, i) => (
                        <li key={p.id} className="animate-rise" style={{ animationDelay: `${i * 40}ms` }}>
                          <DemoPracticeCard
                            p={p}
                            session={session}
                            summary={summaries[p.id]}
                            onStart={(x) => requestStart(x, x.questionIds)}
                            onPick={openPick}
                            onReport={(x) => openReport(x)}
                            onPreview={setPreview}
                            onClear={(x) => askClear(x)}
                            onRestart={(x) => askClear(x, undefined, true)}
                            onResume={resume}
                          />
                        </li>
                      ))}
                    </ul>
                  ) : (
                    <div className="grid place-items-center rounded-[28px] border border-dashed border-border bg-card/60 py-20 text-center">
                      <IconFileText className="size-8 text-slate-10" />
                      <p className="mt-3 text-sm text-muted-foreground">没有符合筛选条件的练习</p>
                    </div>
                  )}
                </div>
              </>
            )}

            {page === 'pick' && current && (
              <DemoPracticeDetail
                practice={current}
                session={session}
                results={questionResults}
                onStart={(ids) => startQuestions(current, ids)}
                onClear={(ids) => askClear(current, ids)}
                onRestart={(ids) => askClear(current, ids, true)}
                onViewQuestion={(id) => openReport(current, id, 'pick')}
                onRemoveQuestion={(id) => removeQuestion(current, id)}
                onResume={resume}
              />
            )}

            {page === 'report' && (
              <div className="mx-auto max-w-[1480px] space-y-10 px-5 pt-6 pb-16 md:px-8 md:pt-8">
                {questions.length ? (
                  <>
                    <Overview questions={questions} students={students} counts={counts} totalStudents={N} />
                    {mode === 'question' && (
                      <QuestionsView
                        questions={questions}
                        counts={counts}
                        scrollRoot={mainRef}
                        onDetail={(i, el) => {
                          invoker.current = el;
                          setDetail(i);
                        }}
                        gallery={galleryInfo}
                        onGallery={setGalleryIdx}
                      />
                    )}
                    {mode === 'student' && (
                      <StudentView
                        students={students}
                        questions={questions}
                        onScore={(name) => setScoreTarget({ type: 'student', name })}
                        scores={scores}
                      />
                    )}
                    {mode === 'group' && (
                      <GroupView
                        students={students}
                        onScore={(name) => setScoreTarget({ type: 'group', name })}
                        scores={scores}
                      />
                    )}
                  </>
                ) : (
                  <p className="py-32 text-center text-sm text-muted-foreground">暂无作答数据</p>
                )}
              </div>
            )}
          </main>

          {page === 'list' && (
            <Header
              showBack={false}
              onTool={onTool}
              left={
                <div className="flex items-center gap-2">
                  <FilterSelect
                    label="科目"
                    value={subject}
                    onChange={setSubject}
                    options={subjects.map((x) => ({ value: x, label: x === '全部' ? '全部科目' : x }))}
                  />
                  <FilterSelect
                    label="状态"
                    value={statusFilter}
                    onChange={setStatusFilter}
                    options={[
                      { value: 'all', label: '全部状态' },
                      ...Object.entries(statusMeta).map(([value, m]) => ({ value, label: m.label })),
                    ]}
                  />
                </div>
              }
              center={
                <div className="flex items-center gap-2">
                  {surface === 'interactive' && demoQuickActions}
                  {exitPill}
                </div>
              }
            />
          )}
          {page === 'pick' && current && (
            <Header
              title={pageTitle.pick}
              onTool={onTool}
              center={
                <div className="flex items-center gap-2">
                  {surface === 'interactive' && (
                    <>
                      <RawButton
                        type="button"
                        onClick={() => void captureScreen(true, false)}
                        className="flex h-9 shrink-0 items-center gap-1.5 rounded-full border border-border bg-card px-4 text-sm font-medium whitespace-nowrap text-muted-foreground transition hover:border-slate-10 hover:text-foreground"
                      >
                        <IconScreenCapture className="size-4" />
                        截图加题
                      </RawButton>
                      <RawButton
                        type="button"
                        onClick={() => handleOpenDemoPaper(true)}
                        className="flex h-9 shrink-0 items-center gap-1.5 rounded-full border border-border bg-card px-4 text-sm font-medium whitespace-nowrap text-muted-foreground transition hover:border-slate-10 hover:text-foreground"
                      >
                        <IconFileText className="size-4" />
                        无题练习
                      </RawButton>
                    </>
                  )}
                  {current.answered.length > 0 && (
                    <RawButton
                      type="button"
                      disabled={session?.practiceId === current.id}
                      onClick={() => askClear(current)}
                      className="flex h-9 shrink-0 items-center gap-1.5 rounded-full px-3.5 text-sm font-medium whitespace-nowrap text-red-11 transition hover:bg-red-3 disabled:opacity-40"
                    >
                      <IconTrash className="size-4" />
                      清除全部
                    </RawButton>
                  )}
                  {current.answered.length > 0 && (
                    <RawButton
                      type="button"
                      onClick={() => openReport(current, null, 'pick')}
                      className="flex h-9 shrink-0 items-center gap-1.5 rounded-full bg-foreground px-4 text-sm font-medium whitespace-nowrap text-card transition hover:opacity-90"
                    >
                      <IconBarChart className="size-4" />
                      查看报告
                    </RawButton>
                  )}
                  {current.answered.length === 0 &&
                    session?.practiceId !== current.id &&
                    current.questionIds.length > 0 && (
                      <RawButton
                        type="button"
                        onClick={() => startQuestions(current, current.questionIds)}
                        className="flex h-9 shrink-0 items-center gap-1.5 rounded-full bg-primary px-5 text-sm font-semibold whitespace-nowrap text-primary-foreground shadow-accent transition hover:brightness-110"
                      >
                        <IconPlay className="size-3.5 fill-current" />
                        整份开始练习
                      </RawButton>
                    )}
                  {current.answered.length > 0 &&
                    current.questionIds.some(
                      (id) =>
                        !current.answered.includes(id) &&
                        !(session?.practiceId === current.id && session.questionIds.includes(id)),
                    ) && (
                      <RawButton
                        type="button"
                        onClick={() =>
                          startQuestions(
                            current,
                            current.questionIds.filter(
                              (id) =>
                                !current.answered.includes(id) &&
                                !(session?.practiceId === current.id && session.questionIds.includes(id)),
                            ),
                          )
                        }
                        className="flex h-9 shrink-0 items-center gap-1.5 rounded-full bg-primary px-5 text-sm font-semibold whitespace-nowrap text-primary-foreground shadow-accent transition hover:brightness-110"
                      >
                        <IconPlay className="size-3.5 fill-current" />
                        作答剩余题
                      </RawButton>
                    )}
                </div>
              }
              actions={exitPill}
            />
          )}
          {page === 'report' && (
            <Header
              title={pageTitle.report}
              mode={mode}
              onMode={changeMode}
              onTool={onTool}
              actions={exitPill}
              demo={{
                canFinish: counts.some((c) => c.pending > 0),
                onFinish: () => gradeNext(),
                onReset: () => gradeNext(true),
              }}
            />
          )}
        </div>
      )}

      <DetailDialog
        index={detail}
        question={detail === null ? undefined : questions[detail]}
        counts={detail === null ? undefined : counts[detail]}
        buckets={buckets}
        onClose={() => {
          setDetail(null);
          if (invoker.current?.isConnected) invoker.current.focus();
        }}
      />
      <ScoreDialog
        target={scoreTarget}
        current={scoreTarget ? (scores[scoreTarget.name] ?? 0) : 0}
        onClose={() => setScoreTarget(null)}
        onConfirm={confirmScore}
      />
      <DemoPreviewDialog practice={preview} onClose={() => setPreview(null)} />
      <PaperPracticeDialog
        open={paperOpen}
        room={20}
        startNumber={(current?.questionIds.length ?? 0) + 1}
        targets={moduleList.map((p) => ({ id: p.id, name: p.title }))}
        defaultTargetId={paperDefaultTarget}
        newPracticeName={paperNewName}
        onClose={() => setPaperOpen(false)}
        onAdd={handleAddDemoPaper}
      />
      <ConfirmDialog config={confirm} onClose={() => setConfirm(null)} />

      {galleryQ && current && galleryIdx !== null && (
        <Suspense fallback={null}>
          <AnswerGallery
            question={galleryQ}
            submissions={galleryInfo?.[galleryIdx]?.submissions ?? []}
            views={galleryInfo?.[galleryIdx]?.views ?? {}}
            excellent={galleryExcellent}
            onView={(name, v) =>
              setViews((prev) => ({ ...prev, [answerKey(current.id, galleryQ.originalIndex, name)]: v }))
            }
            onToggleExcellent={(name) => {
              const k = answerKey(current.id, galleryQ.originalIndex, name);
              const on = !excellent.has(k);
              setExcellent((prev) => {
                const next = new Set(prev);
                if (on) next.add(k);
                else next.delete(k);
                return next;
              });
              notify(on ? `已将 ${name} 标为优秀作答` : `已取消 ${name} 的优秀作答`);
            }}
            onClose={() => setGalleryIdx(null)}
          />
        </Suspense>
      )}

      <div
        role="status"
        aria-live="polite"
        className="pointer-events-none fixed inset-x-0 bottom-24 z-[60] flex justify-center"
      >
        {toastMsg && (
          <div
            key={toastMsg.id}
            className="animate-rise rounded-full bg-hero px-5 py-2.5 text-sm text-white shadow-pop"
          >
            {toastMsg.text}
          </div>
        )}
      </div>
    </div>
  );
}

function DemoSessionBanner({
  session,
  practice,
  total,
  onResume,
}: {
  session: DemoSession;
  practice: DemoPractice;
  total: number;
  onResume: () => void;
}) {
  const elapsed = useElapsed(session.startedAt);
  const done = Object.keys(session.submitted).length;
  const scope = sessionLabel(practice, session);
  return (
    <div className="mx-auto max-w-[1180px] px-5 pt-6 md:px-8">
      <div className="animate-rise flex flex-wrap items-center gap-x-5 gap-y-3 rounded-[22px] bg-hero px-5 py-4 text-white shadow-card md:px-6">
        <span className="relative flex size-2.5">
          <span className="absolute inset-0 animate-ping rounded-full bg-live-dot opacity-70" />
          <span className="relative size-2.5 rounded-full bg-live-dot" />
        </span>
        <div className="min-w-0 flex-1">
          <div className="truncate font-medium">
            正在作答 · {practice.title}
            <span className="ml-2 text-white/55">{scope}</span>
          </div>
          <div className="mt-0.5 text-xs text-white/55 tabular-nums">
            已提交 {done}/{total} 人 · 计时 {fmtTime(elapsed)}
          </div>
        </div>
        <RawButton
          type="button"
          onClick={onResume}
          className="rounded-full bg-white px-5 py-2 text-sm font-semibold text-hero transition hover:bg-white/90"
        >
          返回作答
        </RawButton>
      </div>
    </div>
  );
}

function DemoPracticeCard({
  p,
  session,
  summary,
  onStart,
  onPick,
  onReport,
  onPreview,
  onClear,
  onRestart,
  onResume,
}: {
  p: DemoPractice;
  session: DemoSession | null;
  summary?: Summary | undefined;
  onStart: (p: DemoPractice) => void;
  onPick: (p: DemoPractice) => void;
  onReport: (p: DemoPractice) => void;
  onPreview: (p: DemoPractice) => void;
  onClear: (p: DemoPractice) => void;
  onRestart: (p: DemoPractice) => void;
  onResume: () => void;
}) {
  const cover = coverForSubject(p.subject);
  const status = statusOf(p, session);
  const meta = statusMeta[status];
  const interactive = p.module === 'interactive';
  const live = status === 'live';
  const hasData = p.answered.length > 0;
  const ai = aiProgress(p, isAiQuestion);
  const [menu, setMenu] = useState(false);
  const menuRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!menu) return;
    const close = (e: PointerEvent) => !menuRef.current?.contains(e.target as Node) && setMenu(false);
    document.addEventListener('pointerdown', close);
    return () => document.removeEventListener('pointerdown', close);
  }, [menu]);

  const item = (fn: () => void) => () => {
    setMenu(false);
    fn();
  };

  return (
    <article
      className={`relative flex flex-wrap items-center gap-5 rounded-[24px] border bg-card p-4 pr-5 shadow-card transition md:flex-nowrap md:gap-6 md:p-5 md:pr-6 ${
        live ? 'border-primary/40 ring-4 ring-primary/10' : 'border-border'
      } ${menu ? 'z-20' : ''}`}
    >
      <div
        aria-hidden="true"
        className={`relative grid h-[88px] w-[120px] shrink-0 place-items-center overflow-hidden rounded-2xl text-white ${cover.bgClass}`}
      >
        <span className="cover-dots absolute inset-0 opacity-20" />
        <span className="absolute -right-6 -bottom-8 size-24 rounded-full bg-white/15" />
        <span className="relative font-serif text-[34px] font-semibold">{cover.glyph}</span>
      </div>

      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-2.5">
          <h2 className="truncate text-[19px] font-semibold">{p.title}</h2>
          <span className={`flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ${meta.tone}`}>
            {live && <span className="size-1.5 animate-pulse rounded-full bg-white" />}
            {meta.label}
          </span>
          <AiChip state={ai.state} done={ai.done} total={ai.total} />
        </div>
        <div className="mt-2.5 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-sm text-muted-foreground">
          <Chip>{p.subject}</Chip>
          <span>{p.questionIds.length} 道题</span>
          <span className="flex items-center gap-1.5 tabular-nums">
            <IconCalendarClock className="size-3.5" />
            {p.time}
          </span>
          {summary && (
            <span className="flex items-center gap-3 text-muted-foreground">
              <span className="h-3 w-px bg-border" />
              正确率 <b className="font-semibold text-foreground">{summary.accuracy}%</b>
              <span className="text-muted-foreground">提交 {summary.submitted} 人</span>
            </span>
          )}
        </div>
        {interactive && (
          <div className="mt-3 flex items-center gap-3">
            <div className="flex gap-1" aria-label={`已答 ${p.answered.length} / ${p.questionIds.length} 题`}>
              {p.questionIds.map((id) => {
                const isLive = session?.practiceId === p.id && session.questionIds.includes(id);
                return (
                  <i
                    key={id}
                    className={`block h-1.5 w-6 rounded-full ${isLive ? 'animate-pulse bg-primary' : p.answered.includes(id) ? 'bg-green-11' : 'bg-border'}`}
                  />
                );
              })}
            </div>
            <span className="text-xs text-muted-foreground tabular-nums">
              已答 {p.answered.length}/{p.questionIds.length}
            </span>
          </div>
        )}
      </div>

      <div className="flex w-full items-center justify-end gap-2 md:w-auto">
        {interactive && (
          <ActionButton variant="outline" onClick={() => onPick(p)} icon={<IconListChecks className="size-4" />}>
            选题练习
          </ActionButton>
        )}
        {live ? (
          <ActionButton variant="accent" onClick={onResume} icon={<IconPlay className="size-3.5 fill-current" />}>
            返回作答
          </ActionButton>
        ) : hasData ? (
          <ActionButton variant="ink" onClick={() => onReport(p)} icon={<IconBarChart className="size-4" />}>
            查看报告
          </ActionButton>
        ) : (
          <ActionButton
            variant="accent"
            onClick={() => onStart(p)}
            icon={<IconPlay className="size-3.5 fill-current" />}
          >
            开始练习
          </ActionButton>
        )}
        <div ref={menuRef} className="relative">
          <RawButton
            type="button"
            aria-label="更多操作"
            aria-haspopup="menu"
            aria-expanded={menu}
            onClick={() => setMenu((v) => !v)}
            className="grid size-10 place-items-center rounded-full text-muted-foreground transition hover:bg-muted"
          >
            <IconMoreHorizontal className="size-5" />
          </RawButton>
          {menu && (
            <div
              role="menu"
              className="animate-rise absolute top-full right-0 mt-2 w-52 rounded-2xl border border-border bg-card p-1.5 shadow-pop"
            >
              <RawButton
                role="menuitem"
                type="button"
                onClick={item(() => onPreview(p))}
                className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2.5 text-left text-sm text-muted-foreground transition hover:bg-muted"
              >
                <IconEye className="size-4" />
                预览题目
              </RawButton>
              {hasData && (
                <RawButton
                  role="menuitem"
                  type="button"
                  disabled={live}
                  onClick={item(() => onRestart(p))}
                  className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2.5 text-left text-sm text-muted-foreground transition hover:bg-muted disabled:pointer-events-none disabled:opacity-40"
                >
                  <IconRotateCcw className="size-4" />
                  清空并重新练习
                </RawButton>
              )}
              {hasData && (
                <RawButton
                  role="menuitem"
                  type="button"
                  disabled={live}
                  onClick={item(() => onClear(p))}
                  className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2.5 text-left text-sm text-red-11 transition hover:bg-red-3 disabled:pointer-events-none disabled:opacity-40"
                >
                  <IconTrash className="size-4" />
                  清除作答数据
                </RawButton>
              )}
              {live && <p className="px-3 pt-1 pb-1.5 text-xs text-muted-foreground">作答进行中，结束后才能清除数据</p>}
            </div>
          )}
        </div>
      </div>
    </article>
  );
}

function DemoPracticeDetail({
  practice: p,
  session,
  results,
  onStart,
  onClear,
  onRestart,
  onViewQuestion,
  onResume,
  onRemoveQuestion,
}: {
  practice: DemoPractice;
  session: DemoSession | null;
  results: Record<number, QuestionResult>;
  onStart: (ids: number[]) => void;
  onClear: (ids: number[]) => void;
  onRestart: (ids: number[]) => void;
  onViewQuestion: (id: number) => void;
  onResume: () => void;
  onRemoveQuestion: (id: number) => void;
}) {
  const liveHere = session?.practiceId === p.id;
  const liveIds = useMemo(() => (liveHere && session ? session.questionIds : []), [liveHere, session]);
  const total = p.questionIds.length;
  const done = p.answered.length;
  const remaining = p.questionIds.filter((id) => !p.answered.includes(id) && !liveIds.includes(id));
  const [picked, setPicked] = useState<number[]>([]);
  const selectable = p.questionIds.filter((id) => !liveIds.includes(id));
  const selected = useMemo(
    () => p.questionIds.filter((id) => picked.includes(id) && !liveIds.includes(id)),
    [p, picked, liveIds],
  );
  const selectedAnswered = selected.filter((id) => p.answered.includes(id));
  const nos = (ids: number[]) => ids.map((id) => p.questionIds.indexOf(id) + 1);
  const toggle = (id: number) =>
    setPicked((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));
  const allSelected = selected.length === selectable.length && selectable.length > 0;

  return (
    <div className="mx-auto max-w-[1180px] space-y-6 px-5 pt-8 pb-28 md:px-8 md:pt-12">
      <section className="flex flex-wrap items-end justify-between gap-6">
        <div>
          <h1 className="font-serif text-[32px] leading-tight font-semibold md:text-[36px]">{p.title}</h1>
          <div className="mt-3 flex items-center gap-4">
            <div className="flex gap-1">
              {p.questionIds.map((id) => (
                <i
                  key={id}
                  className={`block h-1.5 w-7 rounded-full ${
                    liveIds.includes(id)
                      ? 'animate-pulse bg-primary'
                      : p.answered.includes(id)
                        ? 'bg-green-11'
                        : 'bg-border'
                  }`}
                />
              ))}
            </div>
            <span className="text-sm text-muted-foreground tabular-nums">
              已答 <b className="font-semibold text-foreground">{done}</b> / {total} 题
            </span>
          </div>
        </div>
      </section>

      <div className="flex flex-wrap items-center gap-2">
        <RawButton
          type="button"
          disabled={!selectable.length}
          onClick={() => setPicked(allSelected ? [] : selectable)}
          className="rounded-full bg-card px-4 py-2 text-sm font-medium text-muted-foreground ring-1 ring-border transition ring-inset hover:text-foreground hover:ring-slate-10 disabled:opacity-40"
        >
          {allSelected ? '取消全选' : '全选'}
        </RawButton>
        {remaining.length > 0 && done > 0 && (
          <RawButton
            type="button"
            onClick={() => setPicked(remaining)}
            className="rounded-full bg-card px-4 py-2 text-sm font-medium text-muted-foreground ring-1 ring-border transition ring-inset hover:text-foreground hover:ring-slate-10"
          >
            选未答 {remaining.length}
          </RawButton>
        )}
      </div>

      <ol className="space-y-3">
        {p.questionIds.map((id, k) => {
          const q = getQuestion(id);
          const r = results[id];
          const answered = p.answered.includes(id);
          const isLive = liveIds.includes(id);
          const isSel = selected.includes(id);
          return (
            <li
              key={id}
              className={`animate-rise flex flex-wrap items-center gap-x-5 gap-y-4 rounded-[24px] border bg-card p-4 shadow-card transition md:flex-nowrap md:py-5 md:pr-7 md:pl-3 ${
                isLive
                  ? 'border-primary/40 ring-4 ring-primary/10'
                  : isSel
                    ? 'border-primary ring-4 ring-primary/15'
                    : 'border-border'
              }`}
              style={{ animationDelay: `${k * 30}ms` }}
            >
              <RawButton
                type="button"
                disabled={isLive}
                onClick={() => toggle(id)}
                aria-pressed={isSel}
                className="group flex min-w-0 flex-1 items-center gap-4 rounded-2xl p-1 text-left disabled:cursor-default"
              >
                <span className="grid size-11 shrink-0 place-items-center">
                  <span
                    className={`grid size-6 place-items-center rounded-lg border-2 transition ${
                      isSel
                        ? 'border-primary bg-primary text-primary-foreground'
                        : isLive
                          ? 'border-border bg-muted'
                          : 'border-slate-10/70 group-hover:border-primary'
                    }`}
                  >
                    {isSel && <IconCheckmark1 className="size-4" strokeWidth={3.5} />}
                  </span>
                </span>
                <span className="font-serif text-[34px] leading-none font-semibold text-foreground">
                  {String(k + 1).padStart(2, '0')}
                </span>
                <span className="min-w-0 flex-1">
                  <span className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
                    <Chip>{q.type}</Chip>
                    {isAiQuestion(id) && (
                      <AiChip
                        state={!answered ? 'none' : p.graded.includes(id) ? 'done' : 'grading'}
                        done={0}
                        total={0}
                        idle={!answered && !isLive}
                      />
                    )}
                  </span>
                  <span className="mt-2 line-clamp-2 block text-[15px] leading-7 text-muted-foreground">
                    {q.custom ? <QuestionVisual q={q} variant="thumb" /> : q.stem}
                  </span>
                </span>
              </RawButton>

              <div className="flex w-full items-center justify-end gap-3 md:w-auto">
                {answered && r && !isLive && (
                  <div className="mr-1 min-w-[88px] text-right">
                    <div
                      className="text-[22px] leading-none font-semibold tabular-nums"
                      style={{ color: r.rate === null ? undefined : rateColor(r.rate) }}
                    >
                      {r.rate === null ? '--' : `${r.rate}%`}
                    </div>
                    <div className="mt-1 flex items-center justify-end gap-1 text-xs text-muted-foreground">
                      提交 {r.submitted} 人{r.pending > 0 && <IconSparkles className="size-3 text-violet-11" />}
                    </div>
                  </div>
                )}
                {isLive ? (
                  <ActionButton
                    variant="accent"
                    onClick={onResume}
                    icon={<span className="size-2 animate-pulse rounded-full bg-white" />}
                  >
                    作答中 · 返回
                  </ActionButton>
                ) : answered ? (
                  <>
                    <RawButton
                      type="button"
                      aria-label="重新作答"
                      onClick={() => onRestart([id])}
                      className="grid size-10 place-items-center rounded-full border border-border text-muted-foreground transition hover:border-slate-10 hover:text-foreground"
                    >
                      <IconRotateCcw className="size-4" />
                    </RawButton>
                    <ActionButton variant="outline" onClick={() => onViewQuestion(id)}>
                      查看结果 <IconChevronRight className="-mr-1 size-4" />
                    </ActionButton>
                  </>
                ) : (
                  <>
                    {q.custom && (
                      <RawButton
                        type="button"
                        aria-label="删除此题"
                        onClick={() => onRemoveQuestion(id)}
                        className="grid size-10 place-items-center rounded-full border border-border text-muted-foreground transition hover:border-slate-10 hover:text-foreground"
                      >
                        <IconTrash className="size-4" />
                      </RawButton>
                    )}
                    <ActionButton
                      variant="accent"
                      onClick={() => onStart([id])}
                      icon={<IconPlay className="size-3.5 fill-current" />}
                    >
                      开始作答
                    </ActionButton>
                  </>
                )}
              </div>
            </li>
          );
        })}
      </ol>

      {selected.length > 0 && (
        <div className="pointer-events-none sticky bottom-4 z-10 flex justify-center">
          <div className="animate-rise pointer-events-auto flex w-full max-w-[860px] flex-wrap items-center gap-x-5 gap-y-3 rounded-[24px] bg-hero px-5 py-3.5 text-white shadow-pop">
            <div className="min-w-0 flex-1">
              <div className="flex items-baseline gap-2">
                <span className="text-lg font-semibold tabular-nums">已选 {selected.length} 题</span>
                <span className="truncate text-sm text-white/55">第 {rangeLabel(nos(selected))} 题</span>
              </div>
              {selectedAnswered.length > 0 && (
                <div className="mt-0.5 text-xs text-wrong-light">
                  含 {selectedAnswered.length} 道已答题，重新作答会清空其数据
                </div>
              )}
            </div>
            <div className="flex items-center gap-2">
              <RawButton
                type="button"
                onClick={() => setPicked([])}
                aria-label="取消选择"
                className="grid size-10 place-items-center rounded-full text-white/70 transition hover:bg-white/10 hover:text-white"
              >
                <IconClose className="size-4" />
              </RawButton>
              {selectedAnswered.length > 0 && (
                <RawButton
                  type="button"
                  onClick={() => onClear(selectedAnswered)}
                  className="flex items-center gap-1.5 rounded-full px-4 py-2.5 text-sm font-medium text-wrong-light transition hover:bg-white/10"
                >
                  <IconTrash className="size-4" /> 清除数据
                </RawButton>
              )}
              <RawButton
                type="button"
                onClick={() => onStart(selected)}
                className="flex items-center gap-1.5 rounded-full bg-primary py-2.5 pr-5 pl-4 text-sm font-semibold text-primary-foreground shadow-accent transition hover:brightness-110"
              >
                <IconPlay className="size-3.5 fill-current" />
                {selected.length === total
                  ? '整份开始'
                  : selected.length === 1
                    ? '开始作答'
                    : `一起作答 ${selected.length} 题`}
              </RawButton>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function DemoLiveSession({
  practice,
  session,
  names,
  onEnd,
  onTool,
}: {
  practice: DemoPractice;
  session: DemoSession;
  names: string[];
  onEnd: () => void;
  onTool: (action: 'back' | 'min' | 'close') => void;
}) {
  const elapsed = useElapsed(session.startedAt);
  const submitted = session.submitted;
  const single = session.questionIds.length === 1;
  const [filter, setFilter] = useState<'all' | 'done' | 'todo'>('all');
  const [showQuestions, setShowQuestions] = useState(session.scope === 'part');
  const [confirming, setConfirming] = useState(false);
  const confirmTimer = useRef(0);
  useEffect(() => () => window.clearTimeout(confirmTimer.current), []);

  const done = Object.keys(submitted).length;
  const todo = names.length - done;
  const pct = Math.round((done / names.length) * 100);
  const visible = useMemo(
    () => names.filter((n) => (filter === 'all' ? true : filter === 'done' ? n in submitted : !(n in submitted))),
    [names, filter, submitted],
  );
  const questions = session.questionIds.map((id) => ({ ...getQuestion(id), no: practice.questionIds.indexOf(id) + 1 }));

  const end = () => {
    if (todo > 0 && !confirming) {
      setConfirming(true);
      window.clearTimeout(confirmTimer.current);
      confirmTimer.current = window.setTimeout(() => setConfirming(false), 3500);
      return;
    }
    onEnd();
  };

  return (
    <div className="flex h-full flex-col">
      <main className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
        <div className="mx-auto max-w-[1480px] space-y-6 px-5 pt-6 pb-16 md:px-8 md:pt-8">
          <section className="relative overflow-hidden rounded-[28px] bg-hero p-6 text-white shadow-card md:p-8">
            <div
              aria-hidden="true"
              className="hero-glow pointer-events-none absolute -top-40 right-10 size-[420px] rounded-full opacity-50 blur-3xl"
            />
            <div className="relative flex flex-wrap items-end justify-between gap-6">
              <div>
                <div className="flex items-center gap-2 text-xs font-medium tracking-[0.18em] text-white/55">
                  <span className="relative flex size-2">
                    <span className="absolute inset-0 animate-ping rounded-full bg-live-dot opacity-70" />
                    <span className="relative size-2 rounded-full bg-live-dot" />
                  </span>
                  作答进行中
                </div>
                <h1 className="mt-2 font-serif text-2xl font-semibold md:text-[28px]">{practice.title}</h1>
                <div className="mt-1.5 text-sm text-white/55">
                  {sessionLabel(practice, session)}
                  {!single && ` · ${questions.length} 道题`}
                </div>
              </div>
              <dl className="flex flex-wrap gap-x-10 gap-y-4">
                <div>
                  <dt className="text-xs text-white/55">已提交</dt>
                  <dd className="mt-1.5 flex items-baseline gap-1">
                    <span className="text-[44px] leading-none font-semibold tracking-[-0.03em] text-live-dot tabular-nums">
                      {done}
                    </span>
                    <span className="text-sm text-white/55">人</span>
                  </dd>
                </div>
                <div>
                  <dt className="text-xs text-white/55">未提交</dt>
                  <dd className="mt-1.5 flex items-baseline gap-1">
                    <span
                      className={`text-[44px] leading-none font-semibold tracking-[-0.03em] tabular-nums ${todo === 0 ? 'text-white/30' : ''}`}
                    >
                      {todo}
                    </span>
                    <span className="text-sm text-white/55">人</span>
                  </dd>
                </div>
                <div>
                  <dt className="flex items-center gap-1.5 text-xs text-white/55">
                    <IconClock className="size-3.5" /> 作答计时
                  </dt>
                  <dd className="mt-1.5 text-[44px] leading-none font-semibold tracking-[-0.03em] tabular-nums">
                    {fmtTime(elapsed)}
                  </dd>
                </div>
              </dl>
            </div>
            <div className="relative mt-7">
              <div className="h-1.5 overflow-hidden rounded-full bg-white/10">
                <i
                  className="block h-full rounded-full bg-live-dot transition-[width] duration-700"
                  style={{ width: `${pct}%` }}
                />
              </div>
            </div>
          </section>

          {showQuestions && (
            <section
              aria-label="题目"
              className="animate-rise rounded-[28px] border border-border bg-card p-5 shadow-card md:p-6"
            >
              <div className="mb-4 flex items-baseline justify-between">
                <h2 className="font-serif text-lg font-semibold">{single ? '当前题目' : '题目'}</h2>
                {!single && <span className="text-xs text-muted-foreground">{questions.length} 道</span>}
              </div>
              <ol className="scrollbar-thin overscroll-contain grid max-h-[360px] gap-3 overflow-y-auto pr-1 lg:grid-cols-2">
                {questions.map((q) => (
                  <li key={q.no} className="flex gap-3 rounded-2xl border border-muted p-4">
                    <span className="font-serif text-lg leading-none font-semibold text-slate-10">
                      {String(q.no).padStart(2, '0')}
                    </span>
                    <div className="min-w-0">
                      <Chip>{q.type}</Chip>
                      <div className="mt-2 line-clamp-3 text-sm leading-6 text-muted-foreground">
                        {q.custom ? <QuestionVisual q={q} variant="thumb" /> : q.stem}
                      </div>
                    </div>
                  </li>
                ))}
              </ol>
            </section>
          )}

          <section aria-labelledby="demo-roster-title">
            <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
              <h2 id="demo-roster-title" className="font-serif text-xl font-semibold">
                学生作答状态
              </h2>
              <div
                role="radiogroup"
                aria-label="筛选"
                className="flex rounded-full bg-card p-1 ring-1 ring-border ring-inset"
              >
                {(
                  [
                    { key: 'all', label: '全部', n: names.length },
                    { key: 'done', label: '已提交', n: done },
                    { key: 'todo', label: '未提交', n: todo },
                  ] as const
                ).map((f) => (
                  <RawButton
                    key={f.key}
                    role="radio"
                    aria-checked={filter === f.key}
                    onClick={() => setFilter(f.key)}
                    className={`rounded-full px-4 py-1.5 text-sm font-medium transition ${
                      filter === f.key ? 'bg-hero text-white' : 'text-muted-foreground hover:text-foreground'
                    }`}
                  >
                    {f.label} <span className="tabular-nums opacity-70">{f.n}</span>
                  </RawButton>
                ))}
              </div>
            </div>

            <ul className="grid grid-cols-[repeat(auto-fill,minmax(124px,1fr))] gap-3">
              {visible.map((name) => {
                const t = submitted[name];
                const isDone = t !== undefined;
                return (
                  <li
                    key={name}
                    className={`relative flex flex-col items-center rounded-[22px] border px-3 pt-5 pb-4 text-center transition-colors duration-500 ${
                      isDone ? 'border-green-11/25 bg-card shadow-card' : 'border-dashed border-border bg-card/50'
                    }`}
                  >
                    <span className="relative">
                      <Avatar
                        name={name}
                        className={`size-14 text-base transition ${isDone ? '' : 'opacity-45 grayscale'}`}
                      />
                      {isDone && (
                        <span className="animate-pop absolute -right-1 -bottom-1 grid size-6 place-items-center rounded-full bg-green-11 text-white ring-[3px] ring-card">
                          <IconCheckmark1 className="size-3.5" strokeWidth={3} />
                        </span>
                      )}
                    </span>
                    <span
                      className={`mt-3 text-[15px] font-medium ${isDone ? 'text-foreground' : 'text-muted-foreground'}`}
                    >
                      {name}
                    </span>
                    <span className={`mt-1 text-xs tabular-nums ${isDone ? 'text-green-11' : 'text-slate-10'}`}>
                      {isDone ? `${fmtTime(t)} 提交` : '作答中'}
                    </span>
                  </li>
                );
              })}
            </ul>
          </section>
        </div>
      </main>

      <Header
        title="课堂作答"
        onTool={onTool}
        center={
          <RawButton
            type="button"
            onClick={() => setShowQuestions((v) => !v)}
            aria-pressed={showQuestions}
            className="flex items-center gap-2 rounded-full border border-border bg-card px-4 py-2 text-sm font-medium text-muted-foreground transition hover:border-slate-10 hover:text-foreground"
          >
            {showQuestions ? <IconEyeOff className="size-4" /> : <IconEye className="size-4" />}
            {showQuestions ? '隐藏题目' : '显示题目'}
          </RawButton>
        }
        actions={
          <RawButton
            type="button"
            onClick={end}
            className={`mr-2 flex items-center gap-2 rounded-full py-2 pr-5 pl-4 text-sm font-medium text-white transition ${
              confirming ? 'bg-red-11 hover:brightness-110' : 'bg-primary shadow-accent hover:brightness-110'
            }`}
          >
            <IconFlag className="size-4" />
            {confirming ? `仍有 ${todo} 人未提交，确认结束` : '结束答题'}
          </RawButton>
        }
      />
    </div>
  );
}

function DemoPreviewDialog({ practice, onClose }: { practice: DemoPractice | null; onClose: () => void }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (practice && !d.open) d.showModal();
    else if (!practice && d.open) d.close();
  }, [practice]);
  const list = practice ? practice.questionIds.map((id) => getQuestion(id)) : [];

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="demo-preview-title"
      className="m-auto h-[min(720px,92dvh)] w-[min(760px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-border bg-card p-0 text-foreground shadow-pop open:flex open:flex-col"
    >
      {practice && (
        <>
          <header className="flex items-center justify-between gap-4 border-b border-muted px-6 py-5 md:px-8">
            <div>
              <div className="text-xs text-muted-foreground">试卷预览 · {list.length} 道题</div>
              <h2 id="demo-preview-title" className="mt-1 font-serif text-xl font-semibold">
                {practice.title}
              </h2>
            </div>
            <form method="dialog">
              <RawButton
                type="submit"
                aria-label="关闭预览"
                autoFocus
                className="grid size-10 place-items-center rounded-full bg-muted text-muted-foreground transition hover:bg-border hover:text-foreground"
              >
                <IconClose className="size-4" />
              </RawButton>
            </form>
          </header>
          <ol className="scrollbar-thin overscroll-contain min-h-0 flex-1 space-y-3 overflow-y-auto px-6 py-6 md:px-8">
            {list.map((q, i) => (
              <li key={i} className="flex gap-4 rounded-2xl border border-muted p-4">
                <span className="font-serif text-xl leading-none font-semibold text-slate-10">
                  {String(i + 1).padStart(2, '0')}
                </span>
                <div className="min-w-0">
                  <Chip>{q.type}</Chip>
                  <div className="mt-2 text-[15px] leading-7 text-muted-foreground">
                    {q.custom ? <QuestionVisual q={q} variant="thumb" /> : q.stem}
                  </div>
                </div>
              </li>
            ))}
          </ol>
        </>
      )}
    </RawDialog>
  );
}
