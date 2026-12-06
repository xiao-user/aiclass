import { Empty, EmptyHeader, EmptyTitle, EmptyDescription } from '@/components/ui/empty';
import { Table, TableHeader, TableBody, TableRow, TableHead, TableCell } from '@/components/ui/table';
import {
  AccuracyChart,
  AnswerBarChart,
  ClassDistributionChart,
  ClassDistributionLegend,
  type ClassDistributionDatum,
} from './Charts';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Progress } from '@/components/ui/progress';
import { Popover, PopoverTrigger, PopoverContent } from '@/components/ui/popover';
import { Tabs, TabsList, TabsTrigger, TabsContent } from '@/components/ui/tabs';
import { IconCircleCheck, IconCircleMinus, IconHourglass, IconTarget, IconUserRemove } from '@/design/icons';

import { useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import type { ItemView } from '../../../../shared/board-view';
import type { ArchivedLesson } from '../../../../shared/exercise-archive';
import { ExerciseHistory } from './ExerciseHistory';
import type {
  ExerciseQuestion,
  ExerciseStatistics,
  ExerciseStudent,
  ResponseState,
} from '../../../../shared/exercise-statistics';
import { run, useBoardView } from '../../api';
import { MathText } from '../../design/MathText';
import { LocalImage } from '../../design/LocalImage';
import { kpName } from '../../data/knowledge-points';
import { strings } from '../../strings';
import { useLessonReport } from './useLessonReport';

type Dimension = 'questions' | 'students' | 'knowledge';
type Filter = 'all' | 'right' | 'missing' | 'wrong' | 'pending' | 'unassigned';
type Selection = { readonly kind: 'question' | 'student' | 'knowledge'; readonly id: string };
const stateLabels: Record<ResponseState, string> = {
  right: '答对',
  wrong: '答错',
  missing: '未提交',
  pending: '未判定',
  late: '迟交未计入',
  voided: '已作废',
  unassigned: '未参与',
};
const percent = (value: number | null) => (value === null ? '—' : `${Math.round(value * 100)}%`);
const studentLabel = (student: ExerciseStudent, index: number, names: boolean) =>
  names ? `${student.seat} ${student.name}` : `学生 ${index + 1}`;
const questionState = (question: ExerciseQuestion) => {
  if (question.status === 'voided') return '已作废';
  if (question.rate !== null) return percent(question.rate);
  if (question.status === 'open') return '作答中';
  if (!question.submitted) return '暂无作答';
  return question.status === 'closed' ? '待公布答案' : '未判定';
};

const scrollAreas = (body: HTMLElement | null) =>
  body ? [body, ...body.querySelectorAll<HTMLElement>('.exercise-detail-pane')] : [];

const exerciseTitle = (exercise: ExerciseStatistics) => exercise.title || `第 ${exercise.number} 次练习`;

export default function ExerciseStatistics({
  controls,
  hidden,
  archive,
  onArchiveChange,
  onProgress,
  onReview,
  onLibrary,
}: {
  readonly controls: ReactNode;
  readonly hidden: boolean;
  readonly archive: ArchivedLesson | null;
  readonly onArchiveChange: (lesson: ArchivedLesson | null) => void;
  readonly onProgress: (() => void) | undefined;
  readonly onReview: (itemId: string) => void;
  readonly onLibrary: (() => void) | undefined;
}) {
  const view = useBoardView();
  const { report, error: liveError, loading: liveLoading, retry } = useLessonReport(view);
  const loading = !archive && liveLoading;
  const error = archive ? null : liveError;
  const items = archive?.items ?? view?.lesson?.items ?? [];
  const [selectedId, setSelectedId] = useState<string>();
  const [dimension, setDimension] = useState<Dimension>('questions');
  const [filter, setFilter] = useState<Filter>('all');
  const [trail, setTrail] = useState<
    readonly (Selection & {
      readonly fromFilter: Filter;
      readonly scroll: readonly number[];
      readonly focusId: string;
    })[]
  >([]);
  const body = useRef<HTMLDivElement>(null);
  const restoreScroll = useRef<readonly number[]>([]);
  const restoreFocus = useRef('');
  const [names, setNames] = useState(false);
  const [pickerOpen, setPickerOpen] = useState(false);
  const [moreOpen, setMoreOpen] = useState(false);
  const [collecting, setCollecting] = useState(false);
  const [order, setOrder] = useState<{ exerciseId: string; ids: readonly string[] } | null>(null);
  const exercises = archive?.exercises ?? report?.exercises ?? [];
  const exercise = exercises.find((entry) => entry.id === selectedId) ?? exercises.at(-1);
  const [contextId, setContextId] = useState(exercise?.id);
  if (contextId !== exercise?.id) {
    setContextId(exercise?.id);
    setTrail([]);
    setFilter('all');
    setNames(false);
    setOrder(null);
  }
  const selection = trail.at(-1);
  const question =
    selection?.kind === 'question' ? exercise?.questions.find((item) => item.itemId === selection.id) : undefined;
  const questionIndex =
    question && exercise ? exercise.questions.findIndex((entry) => entry.itemId === question.itemId) : -1;
  const previousQuestion = exercise?.questions[questionIndex - 1];
  const nextQuestion = exercise?.questions[questionIndex + 1];
  const hasParticipants = !!exercise?.participants;
  const hasDetails = hasParticipants || exercise?.questions.some((item) => item.status === 'voided');
  const showNames = hasParticipants && (selection ? selection.kind !== 'knowledge' : dimension === 'students');
  const canCollect =
    !!exercise &&
    !archive &&
    !view?.lesson?.ended &&
    exercises.at(-1)?.id === exercise.id &&
    exercise.questions.some((item) => item.status === 'open');
  const canReview =
    question &&
    !archive &&
    !onProgress &&
    !view?.lesson?.ended &&
    (question.status === 'closed' || question.status === 'revealed');
  const firstReview =
    !selection && !archive && !onProgress && !view?.lesson?.ended
      ? exercise?.questions.find((item) => item.status === 'closed' || item.status === 'revealed')
      : undefined;
  const sortedQuestions =
    exercise && order?.exerciseId === exercise.id
      ? [...exercise.questions].sort((a, b) => order.ids.indexOf(a.itemId) - order.ids.indexOf(b.itemId))
      : (exercise?.questions ?? []);
  const reset = () => {
    setTrail([]);
    setFilter('all');
    setNames(false);
  };
  const select = (selection: Selection) => {
    const scroll = scrollAreas(body.current).map((area) => area.scrollTop);
    const focusId = document.activeElement?.id ?? '';
    setTrail((trail) => [...trail, { ...selection, fromFilter: filter, scroll, focusId }]);
    setFilter('all');
  };
  const navigateQuestion = (id: string | undefined) => {
    if (!id) return;
    setTrail((trail) => [...trail.slice(0, -1), { ...trail.at(-1)!, id }]);
    setFilter('all');
  };
  const back = () => {
    restoreScroll.current = trail.at(-1)?.scroll ?? [];
    restoreFocus.current = trail.at(-1)?.focusId ?? '';
    setFilter(trail.at(-1)?.fromFilter ?? 'all');
    setTrail((trail) => trail.slice(0, -1));
  };
  useEffect(() => {
    const hide = () => setNames(false);
    window.addEventListener('blur', hide);
    document.addEventListener('visibilitychange', hide);
    return () => {
      window.removeEventListener('blur', hide);
      document.removeEventListener('visibilitychange', hide);
    };
  }, []);
  useLayoutEffect(() => {
    const target = restoreFocus.current
      ? document.getElementById(restoreFocus.current)
      : selection
        ? body.current?.querySelector<HTMLElement>('[data-exercise-heading]')
        : null;
    target?.focus({ preventScroll: true });
    const pending = new Map<HTMLElement, number>();
    scrollAreas(body.current).forEach((area, index) => {
      const top = restoreScroll.current[index] ?? 0;
      area.scrollTop = top;
      if (area.scrollTop + 1 < top && area.querySelector('img:not([loading="lazy"]), [role="status"]'))
        pending.set(area, top);
    });
    restoreScroll.current = [];
    restoreFocus.current = '';
    const container = body.current;
    if (!container || !pending.size) return;
    const listeners = new AbortController();
    const retry = (event: Event) => {
      if (!(event.target instanceof HTMLImageElement)) return;
      for (const [area, top] of pending) {
        if (!area.contains(event.target)) continue;
        area.scrollTop = top;
        if (area.scrollTop + 1 >= top) pending.delete(area);
      }
      if (!pending.size) listeners.abort();
    };
    container.addEventListener('load', retry, { capture: true, signal: listeners.signal });
    for (const event of ['pointerdown', 'wheel', 'keydown'])
      container.addEventListener(event, () => listeners.abort(), { signal: listeners.signal });
    return () => listeners.abort();
  }, [exercise?.id, dimension, selection]);

  return (
    <section
      className="app exercise-statistics"
      aria-label="练习统计"
      data-detail={selection?.kind}
      data-split={selection?.kind === 'question' || selection?.kind === 'student' || undefined}
      hidden={hidden}
    >
      <header className="topbar">
        <h1 className="topbar-title grow">{exercise ? exerciseTitle(exercise) : '练习统计'}</h1>
        {exercise && <Badge variant="secondary">统计</Badge>}
      </header>
      <Tabs
        className="exercise-statistics-tabs"
        value={dimension}
        onValueChange={(key) => {
          setDimension(key as Dimension);
          reset();
        }}
      >
        <footer className="bottom-dock window-footer exercise-footer">
          <nav className="exercise-history" aria-label="练习记录">
            {onLibrary && (
              <Button size="lg" variant="secondary" onClick={onLibrary}>
                返回题组
              </Button>
            )}
            <ExerciseHistory
              lessonId={archive?.lessonId}
              onSelect={(lesson) => {
                onArchiveChange(lesson);
                setSelectedId(undefined);
                reset();
              }}
            />
            {exercise && exercises.length > 1 && (
              <Popover onOpenChange={setPickerOpen} open={pickerOpen}>
                <PopoverTrigger asChild>
                  <Button size="lg" variant="secondary">
                    切换练习
                  </Button>
                </PopoverTrigger>
                <PopoverContent
                  className="exercise-picker dialog-surface"
                  side="top"
                  align="start"
                  aria-label="选择练习"
                >
                  {exercises.map((entry) => (
                    <Button
                      className={entry.title ? 'exercise-history-row' : undefined}
                      key={entry.id}
                      variant="secondary"
                      aria-pressed={entry.id === exercise.id}
                      onClick={() => {
                        setSelectedId(entry.id);
                        reset();
                        setPickerOpen(false);
                      }}
                    >
                      {entry.title ? (
                        <>
                          <span className="truncate">{entry.title}</span>
                          <span className="muted">
                            {exercises.some((other) => other.id !== entry.id && other.title === entry.title) &&
                              `第 ${entry.number} 次 · `}
                            {entry.questions.length} 题
                          </span>
                        </>
                      ) : (
                        `第 ${entry.number} 次 · ${entry.questions.length} 题`
                      )}
                    </Button>
                  ))}
                </PopoverContent>
              </Popover>
            )}
          </nav>
          <nav className="exercise-browse" aria-label="统计浏览">
            {hasDetails && (
              <TabsList size="lg" aria-label="统计维度">
                <TabsTrigger value="questions">按题目</TabsTrigger>
                <TabsTrigger value="students">按学生</TabsTrigger>
                <TabsTrigger value="knowledge">按知识点</TabsTrigger>
              </TabsList>
            )}

            {selection?.kind === 'question' && question && exercise && (
              <div className="exercise-question-navigation" role="group" aria-label="题目切换">
                <Button
                  size="lg"
                  variant="secondary"
                  onClick={() => navigateQuestion(previousQuestion?.itemId)}
                  disabled={!previousQuestion}
                >
                  上一题
                </Button>
                <span>
                  {questionIndex + 1} / {exercise.questions.length}
                </span>
                <Button
                  size="lg"
                  variant="secondary"
                  onClick={() => navigateQuestion(nextQuestion?.itemId)}
                  disabled={!nextQuestion}
                >
                  下一题
                </Button>
              </div>
            )}

            {hasParticipants && !selection && exercise && exercise.partial + exercise.notSubmitted > 0 && (
              <Button
                size="lg"
                variant="secondary"
                onClick={() => {
                  setDimension('students');
                  reset();
                  setFilter('missing');
                }}
              >
                查看未完成
              </Button>
            )}
            {showNames && (
              <Button size="lg" variant="secondary" onClick={() => setNames((shown) => !shown)}>
                {names ? '隐藏姓名' : '显示姓名'}
              </Button>
            )}
            {hasDetails && !selection && (
              <Popover onOpenChange={setMoreOpen} open={moreOpen}>
                <PopoverTrigger asChild>
                  <Button size="lg" variant="secondary">
                    更多
                  </Button>
                </PopoverTrigger>
                <PopoverContent className="exercise-picker dialog-surface" side="top" align="end" aria-label="统计设置">
                  {dimension === 'questions' && !selection && exercise?.rate !== null && (
                    <Button
                      variant="secondary"
                      aria-pressed={order?.exerciseId === exercise?.id}
                      onClick={() => {
                        setOrder(
                          order?.exerciseId === exercise?.id
                            ? null
                            : {
                                exerciseId: exercise!.id,
                                ids: [...exercise!.questions]
                                  .sort((a, b) => (a.rate ?? 2) - (b.rate ?? 2) || a.position - b.position)
                                  .map((item) => item.itemId),
                              },
                        );
                        setMoreOpen(false);
                      }}
                    >
                      错题优先
                    </Button>
                  )}
                  <strong>统计口径</strong>
                  <p>
                    正确率 = 答对 ÷
                    已判定作答。未提交、未判定、未计入迟交和作废不算答错；部分作答的正确率不代表全班掌握情况。
                  </p>
                  <p>人数表示学生；份数表示逐题作答。收卷后加入且未作答的学生不计入该题分母。</p>
                </PopoverContent>
              </Popover>
            )}
          </nav>
          <div className="exercise-footer-end">
            <div className="exercise-actions">
              {selection && (
                <Button size="lg" variant="secondary" onClick={back}>
                  {trail.at(-2)?.kind === 'student'
                    ? '返回学生'
                    : trail.at(-2)?.kind === 'question'
                      ? '返回题目'
                      : trail.at(-2)?.kind === 'knowledge'
                        ? '返回知识点'
                        : '返回列表'}
                </Button>
              )}
              {exercise && !hasDetails && canCollect && (
                <Button size="lg" onClick={() => void run({ c: 'window.open', kind: 'classroom' })}>
                  查看课堂
                </Button>
              )}
              {hasParticipants && canCollect && (
                <Button
                  size="lg"
                  onClick={() => {
                    setCollecting(true);
                    void run({ c: 'items.close' }).finally(() => setCollecting(false));
                  }}
                  disabled={collecting}
                  aria-busy={collecting}
                >
                  收卷
                </Button>
              )}
              {firstReview && (
                <Button size="lg" onClick={() => onReview(firstReview.itemId)}>
                  开始讲解
                </Button>
              )}
              {canReview && (
                <Button size="lg" onClick={() => onReview(question.itemId)}>
                  讲解第 {question.printedNumber ?? question.position} 题
                </Button>
              )}
              {onProgress && (
                <Button size="lg" variant="secondary" onClick={onProgress}>
                  返回作答进度
                </Button>
              )}
            </div>
            {controls}
          </div>
        </footer>
        <div ref={body} className="sheet-body">
          <TabsContent
            key={`${dimension}:${hasDetails}`}
            className="exercise-tab-content exercise-tabs-panel"
            value={dimension}
          >
            {loading ? (
              <div role="status">正在读取统计…</div>
            ) : error ? (
              <div className="row">
                <span role="alert">{error}</span>
                <Button variant="secondary" onClick={retry}>
                  重试
                </Button>
              </div>
            ) : !exercise ? (
              <Empty>
                <EmptyHeader>
                  <EmptyTitle>还没有开始练习</EmptyTitle>
                  <EmptyDescription>从题组开始练习，或查看之前的练习。</EmptyDescription>
                </EmptyHeader>
              </Empty>
            ) : !hasDetails ? (
              <Empty aria-label="等待参与">
                <EmptyHeader>
                  <EmptyTitle>
                    {view?.lesson?.ended || !canCollect ? '本次练习没有参与记录' : '等待学生加入'}
                  </EmptyTitle>
                  <EmptyDescription>
                    {exerciseTitle(exercise)} · {exercise.questions.length} 题{canCollect ? '已开始' : '已结束'}
                  </EmptyDescription>
                </EmptyHeader>
              </Empty>
            ) : (
              <>
                <ExerciseOverview exercise={exercise} compact={!!selection} />

                {selection?.kind === 'question' && question ? (
                  <QuestionDetail
                    exercise={exercise}
                    question={question}
                    items={items}
                    names={names}
                    filter={filter}
                    setFilter={setFilter}
                    onStudent={(id) => select({ kind: 'student', id })}
                  />
                ) : selection?.kind === 'student' ? (
                  <StudentDetail
                    exercise={exercise}
                    id={selection.id}
                    names={names}
                    onQuestion={(id) => select({ kind: 'question', id })}
                  />
                ) : selection?.kind === 'knowledge' ? (
                  <Card className="exercise-panel">
                    <CardHeader>
                      <div>
                        <CardDescription>知识点下的逐题表现</CardDescription>
                        <CardTitle>
                          <span className="exercise-detail-heading" tabIndex={-1} data-exercise-heading>
                            {kpName(selection.id)}
                          </span>
                        </CardTitle>
                      </div>
                    </CardHeader>
                    <CardContent>
                      <QuestionList
                        questions={exercise.questions.filter((item) => item.kp.includes(selection.id))}
                        items={items}
                        onSelect={(id) => select({ kind: 'question', id })}
                      />
                    </CardContent>
                  </Card>
                ) : dimension === 'students' ? (
                  <>
                    <StudentInsights exercise={exercise} />
                    <Card className="exercise-panel">
                      <CardHeader>
                        <CardTitle>学生明细</CardTitle>
                      </CardHeader>
                      <CardContent>
                        <Tabs value={filter} onValueChange={(key) => setFilter(key as Filter)}>
                          <StudentFilter exercise={exercise} />
                          <TabsContent key={filter} className="exercise-tab-content" value={filter}>
                            <StudentList
                              exercise={exercise}
                              filter={filter}
                              names={names}
                              onSelect={(id) => select({ kind: 'student', id })}
                            />
                          </TabsContent>
                        </Tabs>
                      </CardContent>
                    </Card>
                  </>
                ) : dimension === 'knowledge' ? (
                  <KnowledgeSummary exercise={exercise} onSelect={(id) => select({ kind: 'knowledge', id })} />
                ) : (
                  <>
                    <QuestionInsights exercise={exercise} onSelect={(id) => select({ kind: 'question', id })} />
                    <Card className="exercise-panel">
                      <CardHeader>
                        <CardTitle>题目明细</CardTitle>
                      </CardHeader>
                      <CardContent>
                        <QuestionList
                          questions={sortedQuestions}
                          items={items}
                          onSelect={(id) => select({ kind: 'question', id })}
                        />
                      </CardContent>
                    </Card>
                  </>
                )}
              </>
            )}
          </TabsContent>
        </div>
      </Tabs>
    </section>
  );
}

function ExerciseOverview({ exercise, compact }: { readonly exercise: ExerciseStatistics; readonly compact: boolean }) {
  const active = exercise.questions.filter((question) => question.status !== 'voided');
  const open = active.some((question) => question.status === 'open');
  const judged = exercise.right + exercise.wrong;
  const submissions = [
    { label: '全部提交', count: exercise.complete, tone: 'completion', icon: IconCircleCheck },
    { label: '部分提交', count: exercise.partial, tone: 'partial', icon: IconHourglass },
    { label: '未提交', count: exercise.notSubmitted, tone: 'missing', icon: IconCircleMinus },
    { label: '未参与', count: exercise.unassigned, tone: 'unassigned', icon: IconUserRemove },
  ];
  return (
    <section className="exercise-overview" aria-label="本次练习统计">
      <Card className="exercise-kpi">
        <CardHeader>
          <CardTitle>{compact ? '全部提交' : '提交进度'}</CardTitle>
          {compact ? (
            <strong className="exercise-compact-count">
              {exercise.complete} / {exercise.participants} 人
            </strong>
          ) : (
            <div className="exercise-summary-meta">
              <span>{exercise.participants} 人参与</span>
              <Badge variant={open ? 'default' : 'secondary'}>
                {!active.length ? '已作废' : open ? '作答中' : '已收卷'}
              </Badge>
            </div>
          )}
        </CardHeader>
        {!compact && (
          <CardContent className="exercise-submission-summary">
            <dl className="exercise-submission-metrics">
              {submissions.map(({ label, count, tone, icon: Icon }) => (
                <div key={tone} data-tone={tone}>
                  <dt>
                    <Icon className="exercise-kpi-icon" aria-hidden="true" />
                    {label}
                  </dt>
                  <dd>
                    {count}
                    <span> 人</span>
                  </dd>
                </div>
              ))}
            </dl>
            {active.length > 0 && (
              <div className="exercise-submission-bar" aria-hidden="true">
                {submissions
                  .filter(({ count }) => count > 0)
                  .map(({ tone, count }) => (
                    <span key={tone} data-tone={tone} style={{ flexGrow: count }} />
                  ))}
              </div>
            )}
          </CardContent>
        )}
      </Card>

      <Card className="exercise-kpi exercise-kpi-accuracy" data-tone="accuracy">
        <CardHeader>
          <CardTitle>
            {!compact && <IconTarget className="exercise-kpi-icon" aria-hidden="true" />}
            正确率
          </CardTitle>
          {compact ? (
            <strong className="exercise-compact-count">{percent(exercise.rate)}</strong>
          ) : judged > 0 ? (
            <span className="exercise-summary-meta">已判定 {judged} 份</span>
          ) : null}
        </CardHeader>
        {!compact && (
          <CardContent className="exercise-judgement">
            {judged > 0 ? (
              <>
                <AccuracyChart right={exercise.right} wrong={exercise.wrong} />
                <dl className="exercise-judgement-counts">
                  <div>
                    <dt>答对</dt>
                    <dd className="exercise-state-right">{exercise.right}</dd>
                  </div>
                  <div>
                    <dt>答错</dt>
                    <dd className="exercise-state-wrong">{exercise.wrong}</dd>
                  </div>
                  {!open && exercise.pending > 0 && (
                    <div>
                      <dt>未判定</dt>
                      <dd>{exercise.pending}</dd>
                    </div>
                  )}
                  {exercise.late > 0 && (
                    <div>
                      <dt>迟交未计入</dt>
                      <dd>{exercise.late}</dd>
                    </div>
                  )}
                </dl>
              </>
            ) : (
              <div className="exercise-judgement-copy">
                <strong>{open ? `已收到 ${exercise.submitted} 份作答` : '尚无已判定结果'}</strong>
                {active.some((question) => question.status === 'open' || question.status === 'closed') && (
                  <span>公布答案后显示正确率</span>
                )}
              </div>
            )}
          </CardContent>
        )}
      </Card>
    </section>
  );
}

function questionDistribution(exercise: ExerciseStatistics): ClassDistributionDatum[] {
  return exercise.questions
    .filter((question) => question.status !== 'voided')
    .map((question) => ({
      label: `第${question.printedNumber ?? question.position}题`,
      right: question.right,
      wrong: question.wrong,
      pending: question.pending + question.late,
      missing: question.missing,
      total: question.expected,
    }));
}

function QuestionInsights({
  exercise,
  onSelect,
}: {
  readonly exercise: ExerciseStatistics;
  readonly onSelect: (id: string) => void;
}) {
  const data = questionDistribution(exercise);
  const attention = exercise.questions
    .filter((question) => question.status !== 'voided' && (question.rate !== null || question.missing > 0))
    .sort((a, b) => (a.rate ?? 2) - (b.rate ?? 2) || b.missing - a.missing)
    .slice(0, 3);
  return (
    <div className="exercise-analysis-grid">
      <Card className="exercise-panel exercise-analysis">
        <CardHeader>
          <CardTitle>每题作答构成</CardTitle>
          <ClassDistributionLegend />
        </CardHeader>
        <CardContent>
          {data.length ? (
            <ClassDistributionChart data={data} ariaLabel="每题作答构成百分比" />
          ) : (
            <div className="exercise-analysis-empty">本次练习没有可统计的有效题目</div>
          )}
        </CardContent>
      </Card>

      <Card className="exercise-panel exercise-analysis exercise-attention">
        <CardHeader>
          <CardTitle>优先关注</CardTitle>
        </CardHeader>
        <CardContent>
          {attention.length ? (
            <div className="exercise-attention-list">
              {attention.map((question) => (
                <Button
                  key={question.itemId}
                  variant="secondary"
                  className="exercise-attention-item"
                  onClick={() => onSelect(question.itemId)}
                >
                  <span className="exercise-attention-position">
                    第 {question.printedNumber ?? question.position} 题
                  </span>
                  <Badge variant={question.rate !== null ? 'warning' : 'secondary'}>{questionState(question)}</Badge>
                  <span className="exercise-attention-detail">
                    {question.submitted}/{question.expected} 已交 · {question.missing} 未交
                  </span>
                  <span className="exercise-attention-action">查看题目</span>
                </Button>
              ))}
            </div>
          ) : (
            <div className="exercise-analysis-empty">当前没有需要特别关注的数据</div>
          )}
        </CardContent>
      </Card>
    </div>
  );
}

function StudentInsights({ exercise }: { readonly exercise: ExerciseStatistics }) {
  const total = Math.max(1, exercise.students.length);
  const entries = [
    { label: '全部提交', value: exercise.complete, tone: 'primary' },
    { label: '部分提交', value: exercise.partial, tone: 'warning' },
    { label: '未提交', value: exercise.notSubmitted, tone: 'danger' },
    { label: '未参与', value: exercise.unassigned, tone: 'muted' },
  ] as const;
  return (
    <Card className="exercise-panel exercise-analysis exercise-student-overview">
      <CardHeader>
        <div>
          <CardDescription>全班 {exercise.students.length} 名学生的完成结构</CardDescription>
          <CardTitle>提交分布</CardTitle>
        </div>
      </CardHeader>
      <CardContent className="exercise-student-structure">
        <div className="exercise-student-legend">
          {entries.map((entry) => (
            <div key={entry.label}>
              <div>
                <span data-tone={entry.tone} />
                <small>{entry.label}</small>
                <em>{Math.round((entry.value / total) * 100)}%</em>
              </div>
              <strong>{entry.value}</strong>
              <Progress value={(entry.value / total) * 100} aria-label={`${entry.label}占比`} />
            </div>
          ))}
        </div>
      </CardContent>
    </Card>
  );
}

function QuestionThumbnail({ url, position }: { readonly url: string; readonly position: number }) {
  const ref = useRef<HTMLSpanElement>(null);
  const [visible, setVisible] = useState(false);
  useEffect(() => {
    const observer = new IntersectionObserver((entries) => {
      if (entries.some((entry) => entry.isIntersecting)) {
        setVisible(true);
        observer.disconnect();
      }
    });
    if (ref.current) observer.observe(ref.current);
    return () => observer.disconnect();
  }, []);
  return (
    <span ref={ref} className="exercise-thumbnail">
      {visible && <LocalImage url={url} alt={`第 ${position} 题缩略图`} />}
    </span>
  );
}

function DetailButton({
  id,
  label,
  target,
  onClick,
}: {
  readonly id: string;
  readonly label: '查看题目' | '查看学生';
  readonly target: string;
  readonly onClick: () => void;
}) {
  return (
    <Button id={id} size="lg" variant="secondary" aria-label={`${label} · ${target}`} onClick={onClick}>
      {label}
    </Button>
  );
}

function QuestionList({
  questions,
  items,
  onSelect,
}: {
  readonly questions: readonly ExerciseQuestion[];
  readonly items: readonly ItemView[];
  readonly onSelect: (id: string) => void;
}) {
  const hasJudged = questions.some((question) => question.rate !== null);
  const byId = new Map(items.map((item) => [item.itemId, item]));
  return (
    <Table
      className="exercise-table exercise-question-table"
      data-judged={hasJudged || undefined}
      aria-label="题目统计"
    >
      <TableHeader>
        <TableRow>
          <TableHead scope="col">题目</TableHead>
          <TableHead scope="col">已交</TableHead>
          <TableHead scope="col">{hasJudged ? '正确率' : '状态'}</TableHead>
          {hasJudged && <TableHead scope="col">答错</TableHead>}
          <TableHead scope="col">未提交</TableHead>
          <TableHead scope="col" className="exercise-table-action">
            <span className="sr-only">操作</span>
          </TableHead>
        </TableRow>
      </TableHeader>
      <TableBody>
        {questions.map((question) => (
          <TableRow key={question.itemId} data-question-id={question.itemId}>
            <TableHead scope="row">
              <div className="exercise-question-identity">
                <span className="exercise-question-number">第 {question.printedNumber ?? question.position} 题</span>
                {byId.get(question.itemId)?.figureUrls[0] && (
                  <QuestionThumbnail
                    url={byId.get(question.itemId)!.figureUrls[0]!}
                    position={question.printedNumber ?? question.position}
                  />
                )}
                <div className="exercise-question-summary">
                  <MathText
                    text={
                      question.stem ||
                      (byId.get(question.itemId)?.figureUrls.length ? '截图题' : strings.kinds[question.kind])
                    }
                  />
                </div>
              </div>
            </TableHead>
            <TableCell data-label="已交">
              {question.status === 'voided' ? '—' : `${question.submitted}/${question.expected} 人`}
            </TableCell>
            <TableCell data-label={hasJudged ? '正确率' : '状态'}>
              <div className="exercise-question-rate">
                <strong>{questionState(question)}</strong>
                {question.rate !== null && (
                  <Progress
                    value={question.rate * 100}
                    aria-label={`第 ${question.printedNumber ?? question.position} 题正确率`}
                  />
                )}
              </div>
            </TableCell>
            {hasJudged && (
              <TableCell data-label="答错" className={question.wrong ? 'exercise-state-wrong' : ''}>
                {question.status === 'voided' ? '—' : `${question.wrong} 人`}
              </TableCell>
            )}
            <TableCell data-label="未提交">{question.status === 'voided' ? '—' : `${question.missing} 人`}</TableCell>
            <TableCell className="exercise-table-action">
              <DetailButton
                id={`exercise-question-${question.itemId}`}
                label="查看题目"
                target={`第 ${question.printedNumber ?? question.position} 题`}
                onClick={() => onSelect(question.itemId)}
              />
            </TableCell>
          </TableRow>
        ))}
      </TableBody>
    </Table>
  );
}

function StudentFilter({ exercise }: { readonly exercise: ExerciseStatistics }) {
  const options = [
    { value: 'all', label: '全部' },
    { value: 'missing', label: '未完成' },
    ...(exercise.rate !== null ? [{ value: 'wrong', label: '有错题' }] : []),
    ...(exercise.questions.some((question) => question.status !== 'open')
      ? [{ value: 'pending', label: '未判定' }]
      : []),
    { value: 'unassigned', label: '未参与' },
  ];
  return (
    <TabsList aria-label="学生筛选">
      {options.map((option) => (
        <TabsTrigger key={option.value} value={option.value}>
          {option.label}
        </TabsTrigger>
      ))}
    </TabsList>
  );
}
function StudentList({
  exercise,
  filter,
  names,
  onSelect,
}: {
  readonly exercise: ExerciseStatistics;
  readonly filter: Filter;
  readonly names: boolean;
  readonly onSelect: (id: string) => void;
}) {
  const hasJudged = exercise.rate !== null;
  const students = exercise.students
    .map((student, index) => ({ student, index }))
    .filter(
      ({ student }) =>
        filter === 'all' ||
        (filter === 'unassigned'
          ? !student.assigned
          : filter === 'missing'
            ? student.missing > 0
            : filter === 'wrong'
              ? student.wrong > 0
              : filter === 'right'
                ? student.right > 0
                : student.pending + student.late > 0),
    );
  if (!students.length) return <div className="muted">没有符合条件的学生。</div>;
  return (
    <Table className="exercise-table" aria-label="学生统计">
      <TableHeader>
        <TableRow>
          <TableHead scope="col">学生</TableHead>
          <TableHead scope="col">已交</TableHead>
          {hasJudged ? (
            <>
              <TableHead scope="col">答对</TableHead>

              <TableHead scope="col">答错</TableHead>
            </>
          ) : (
            <TableHead scope="col">状态</TableHead>
          )}
          <TableHead scope="col">未提交</TableHead>
          <TableHead scope="col" className="exercise-table-action">
            <span className="sr-only">操作</span>
          </TableHead>
        </TableRow>
      </TableHeader>
      <TableBody>
        {students.map(({ student, index }) => (
          <TableRow key={student.id}>
            <TableHead scope="row">{studentLabel(student, index, names)}</TableHead>
            <TableCell data-label="已交">
              {student.assigned ? `${student.submitted}/${student.total} 题` : '未参与'}
            </TableCell>
            {hasJudged ? (
              <>
                <TableCell data-label="答对">{student.assigned ? `${student.right} 题` : '—'}</TableCell>

                <TableCell data-label="答错">{student.assigned ? `${student.wrong} 题` : '—'}</TableCell>
              </>
            ) : (
              <TableCell data-label="状态">
                {!student.assigned
                  ? '未参与'
                  : student.total === 0
                    ? '题目已作废'
                    : student.submitted === 0
                      ? '未提交'
                      : student.submitted === student.total
                        ? '全部提交'
                        : '部分提交'}
              </TableCell>
            )}
            <TableCell data-label="未提交">{student.assigned ? `${student.missing} 题` : '—'}</TableCell>
            <TableCell className="exercise-table-action">
              <DetailButton
                id={`exercise-student-${student.id}`}
                label="查看学生"
                target={studentLabel(student, index, names)}
                onClick={() => onSelect(student.id)}
              />
            </TableCell>
          </TableRow>
        ))}
      </TableBody>
    </Table>
  );
}

function QuestionDetail({
  exercise,
  question,
  items,
  names,
  filter,
  setFilter,
  onStudent,
}: {
  readonly exercise: ExerciseStatistics;
  readonly question: ExerciseQuestion;
  readonly items: readonly ItemView[];
  readonly names: boolean;
  readonly filter: Filter;
  readonly setFilter: (value: Filter) => void;
  readonly onStudent: (id: string) => void;
}) {
  const item = items.find((item) => item.itemId === question.itemId);
  const responses = exercise.students.map((student, index) => ({
    student,
    index,
    response: student.responses.find((response) => response.itemId === question.itemId)!,
  }));
  const shown = responses.filter(
    ({ response }) =>
      filter === 'all' || response.state === filter || (filter === 'pending' && response.state === 'late'),
  );
  const frequencies = new Map<string, { count: number; right: number; wrong: number }>();
  if (question.status !== 'open')
    for (const { response } of responses) {
      if (response.answer === null || response.state === 'voided') continue;
      const entry = frequencies.get(response.answer) ?? { count: 0, right: 0, wrong: 0 };
      entry.count++;
      if (response.state === 'right') entry.right++;
      if (response.state === 'wrong') entry.wrong++;
      frequencies.set(response.answer, entry);
    }
  return (
    <section className="exercise-detail" aria-label="题目详情">
      <Card
        className="exercise-panel exercise-original exercise-detail-pane"
        tabIndex={0}
        role="region"
        aria-label="原题"
      >
        <div className="row wrap exercise-question-header">
          <h3 className="exercise-detail-heading" tabIndex={-1} data-exercise-heading>
            <Badge variant="default">第 {question.printedNumber ?? question.position} 题</Badge>
          </h3>
          <span className="muted">
            {strings.kinds[question.kind]} · {questionState(question)}
          </span>
        </div>
        {question.stem && (
          <div className="exercise-question-stem">
            <MathText text={question.stem} />
          </div>
        )}
        {item?.figureUrls.map((url, index) => (
          <LocalImage
            key={url}
            url={url}
            alt={`第 ${question.printedNumber ?? question.position} 题配图 ${index + 1}`}
            className="prepared-figure"
          />
        ))}
        <QuestionOptions item={item} />
        <div className="exercise-question-counts">
          {question.status === 'voided' ? (
            <span>本题已作废，保留原题与作答记录。</span>
          ) : (
            <>
              <span>
                已交 {question.submitted}/{question.expected} 人
              </span>

              {question.rate !== null && (
                <>
                  <span className="exercise-state-right">答对 {question.right} 人</span>

                  <span className="exercise-state-wrong">答错 {question.wrong} 人</span>
                </>
              )}

              <span>未提交 {question.missing} 人</span>
            </>
          )}
        </div>
      </Card>
      <Card
        className="exercise-panel exercise-responses exercise-detail-pane"
        tabIndex={0}
        role="region"
        aria-label="作答详情"
      >
        <h3 className="exercise-panel-title">收到的作答</h3>
        {frequencies.size > 0 ? (
          <div className="exercise-distribution" aria-label="作答分布">
            {[...frequencies]
              .sort((a, b) => b[1].count - a[1].count)
              .slice(0, 6)
              .map(([answer, value]) => {
                const tone =
                  value.right === value.count ? 'success' : value.wrong === value.count ? 'warning' : 'accent';
                const label = tone === 'success' ? '答对' : tone === 'warning' ? '答错' : '未统一判定';
                return (
                  <div className="exercise-answer-bar" key={answer}>
                    <span>
                      <MathText text={answer} />
                    </span>
                    <AnswerBarChart
                      answer={answer}
                      count={value.count}
                      total={question.submitted}
                      tone={tone === 'accent' ? 'primary' : tone}
                      label={label}
                    />
                    <span>{value.count} 人</span>
                  </div>
                );
              })}
            {frequencies.size > 6 && <span className="muted">其余写法见下方作答</span>}
          </div>
        ) : (
          <span className="muted">{question.status === 'open' ? '收卷后显示具体作答' : '暂无有效作答'}</span>
        )}
        {question.status !== 'open' && question.pending > 0 && (
          <span className="muted">未判定 {question.pending} 人</span>
        )}
        {question.late > 0 && <span className="muted">迟交未计入 {question.late} 人</span>}
        <Tabs value={filter} onValueChange={(key) => setFilter(key as Filter)}>
          <TabsList aria-label="作答筛选">
            {[
              { value: 'all', label: '全部' },
              ...(question.rate !== null
                ? [
                    { value: 'right' as const, label: '答对' },
                    { value: 'wrong' as const, label: '答错' },
                  ]
                : []),
              { value: 'missing', label: '未提交' },
              {
                value: 'pending',
                label: question.status === 'open' ? '已提交' : question.late > 0 ? '未判 / 迟交' : '未判定',
              },
            ].map((option) => (
              <TabsTrigger key={option.value} value={option.value}>
                {option.label}
              </TabsTrigger>
            ))}
          </TabsList>

          <TabsContent key={filter} className="exercise-tab-content" value={filter}>
            <div className="exercise-list">
              {!shown.length ? (
                <div className="muted">没有符合条件的作答。</div>
              ) : (
                shown.map(({ student, index, response }) => (
                  <div key={student.id} className="exercise-response-row">
                    <strong>{studentLabel(student, index, names)}</strong>
                    <Badge
                      variant={
                        response.state === 'right'
                          ? 'success'
                          : response.state === 'wrong' || response.state === 'late'
                            ? 'warning'
                            : 'secondary'
                      }
                    >
                      {question.status === 'open' && response.state === 'pending'
                        ? '已提交'
                        : stateLabels[response.state]}
                    </Badge>
                    {response.answer !== null && <MathText text={`作答：${response.answer}`} />}
                    <DetailButton
                      id={`exercise-response-${student.id}`}
                      label="查看学生"
                      target={studentLabel(student, index, names)}
                      onClick={() => onStudent(student.id)}
                    />
                  </div>
                ))
              )}
            </div>
          </TabsContent>
        </Tabs>
      </Card>
    </section>
  );
}
function QuestionOptions({ item }: { readonly item: ItemView | undefined }) {
  const revealed = item?.status === 'revealed' && item.evidence === 'objective';
  return item?.options
    .filter((option) => option.text)
    .map((option) => {
      const correct = revealed && item.key.label.trim().toUpperCase() === option.key.toUpperCase();
      return (
        <Card key={option.key} className="exercise-option" data-correct={correct || undefined}>
          <strong>{option.key.toUpperCase()}.</strong>
          <span className="grow">
            <MathText text={option.text} />
          </span>
          {correct && <Badge variant="success">正确答案</Badge>}
        </Card>
      );
    });
}
function StudentDetail({
  exercise,
  id,
  names,
  onQuestion,
}: {
  readonly exercise: ExerciseStatistics;
  readonly id: string;
  readonly names: boolean;
  readonly onQuestion: (id: string) => void;
}) {
  const index = exercise.students.findIndex((student) => student.id === id);
  const student = exercise.students[index];
  if (!student) return null;
  return (
    <section className="exercise-detail" aria-label="学生详情">
      <Card className="exercise-panel exercise-detail-pane" role="region" aria-label="学生概况" tabIndex={0}>
        <CardHeader>
          <CardTitle>
            <h3 className="exercise-detail-heading" tabIndex={-1} data-exercise-heading>
              {studentLabel(student, index, names)}
            </h3>
          </CardTitle>
          {!student.assigned && <CardDescription>未参与本次练习</CardDescription>}
        </CardHeader>
        {student.assigned && (
          <CardContent>
            <dl className="exercise-student-counts">
              <div>
                <dt>已交</dt>
                <dd>
                  {student.submitted}/{student.total} 题
                </dd>
              </div>
              {exercise.rate !== null && (
                <>
                  <div>
                    <dt>答对</dt>
                    <dd>{student.right} 题</dd>
                  </div>
                  <div>
                    <dt>答错</dt>
                    <dd>{student.wrong} 题</dd>
                  </div>
                </>
              )}
              <div>
                <dt>未提交</dt>
                <dd>{student.missing} 题</dd>
              </div>
            </dl>
          </CardContent>
        )}
      </Card>
      <Card className="exercise-panel exercise-detail-pane" role="region" aria-label="逐题作答" tabIndex={0}>
        <CardHeader>
          <CardTitle>逐题作答</CardTitle>
        </CardHeader>
        <CardContent>
          <div className="exercise-list">
            {student.responses.map((response, index) => {
              const question = exercise.questions[index]!;
              const title = `第 ${question.printedNumber ?? question.position} 题`;
              return (
                <div key={response.itemId} className="exercise-response-row">
                  <strong>{title}</strong>
                  {response.answer !== null && <MathText text={`作答：${response.answer}`} />}
                  <span className={`exercise-state exercise-state-${response.state}`}>
                    {question.status === 'open' && response.state === 'pending'
                      ? '已提交'
                      : stateLabels[response.state]}
                  </span>
                  <DetailButton
                    id={`exercise-question-${response.itemId}`}
                    label="查看题目"
                    target={title}
                    onClick={() => onQuestion(response.itemId)}
                  />
                </div>
              );
            })}
          </div>
        </CardContent>
      </Card>
    </section>
  );
}
function KnowledgeSummary({
  exercise,
  onSelect,
}: {
  readonly exercise: ExerciseStatistics;
  readonly onSelect: (id: string) => void;
}) {
  const kps = [...new Set(exercise.questions.flatMap((question) => question.kp))];
  if (!kps.length)
    return (
      <Empty>
        <EmptyHeader>
          <EmptyTitle>本次练习没有标注知识点</EmptyTitle>
          <EmptyDescription>可按题目或学生查看。</EmptyDescription>
        </EmptyHeader>
      </Empty>
    );
  const rows = kps.map((kp) => {
    const questions = exercise.questions.filter((question) => question.status !== 'voided' && question.kp.includes(kp));
    const right = questions.reduce((sum, question) => sum + question.right, 0);
    const wrong = questions.reduce((sum, question) => sum + question.wrong, 0);
    const pending = questions.reduce((sum, question) => sum + question.pending, 0);
    const late = questions.reduce((sum, question) => sum + question.late, 0);
    const missing = questions.reduce((sum, question) => sum + question.missing, 0);
    return {
      id: kp,
      label: kpName(kp),
      questions,
      right,
      wrong,
      pending,
      late,
      missing,
      total: right + wrong + pending + late + missing,
    };
  });
  return (
    <>
      <Card className="exercise-panel exercise-analysis">
        <CardHeader>
          <div>
            <CardDescription>比较各知识点下的已判定、未判定和未提交构成</CardDescription>
            <CardTitle>知识点掌握信号</CardTitle>
          </div>
        </CardHeader>
        <CardContent>
          <ClassDistributionChart
            data={rows.map((row) => ({
              label: row.label,
              right: row.right,
              wrong: row.wrong,
              pending: row.pending + row.late,
              missing: row.missing,
              total: row.total,
            }))}
            ariaLabel="知识点作答构成百分比"
          />
        </CardContent>
      </Card>
      <Card className="exercise-panel">
        <CardHeader>
          <div>
            <CardTitle>知识点明细</CardTitle>
          </div>
        </CardHeader>
        <CardContent>
          <Table className="exercise-table" aria-label="知识点统计">
            <TableHeader>
              <TableRow>
                <TableHead scope="col">知识点</TableHead>
                <TableHead scope="col">题目</TableHead>
                <TableHead scope="col">正确率</TableHead>
                <TableHead scope="col">已判定</TableHead>
                <TableHead scope="col" className="exercise-table-action">
                  <span className="sr-only">操作</span>
                </TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {rows.map((row) => (
                <TableRow key={row.id}>
                  <TableHead scope="row">{row.label}</TableHead>
                  <TableCell data-label="题目">{row.questions.length} 题</TableCell>
                  <TableCell data-label="正确率">
                    {percent(row.right + row.wrong ? row.right / (row.right + row.wrong) : null)}
                  </TableCell>
                  <TableCell data-label="已判定">{row.right + row.wrong} 份</TableCell>
                  <TableCell className="exercise-table-action">
                    <DetailButton
                      id={`exercise-knowledge-${row.id}`}
                      label="查看题目"
                      target={row.label}
                      onClick={() => onSelect(row.id)}
                    />
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </CardContent>
      </Card>
    </>
  );
}
