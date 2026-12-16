import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { BoardView, LessonReport } from '../../../../shared/board-view';
import { board, run, toast } from '@/api';
import { Button } from '@/components/ui/button';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconCheckmark1, IconClock, IconEye, IconFileText, IconPencilLine, IconTrash } from '@/design/icons';
import DetailDialog from './DetailDialog';
import GroupView from './GroupView';
import Header, { type Mode } from './Header';
import Overview from './Overview';
import QuestionsView from './QuestionsView';
import ScoreDialog, { type ScoreTarget } from './ScoreDialog';
import StudentView from './StudentView';
import { adaptExerciseReport, formatTimestamp, makeRealDetailBuckets } from './real-adapter';
import { buildReportCsv, reportCsvFilename } from './report-export';
import type { Question } from './types';
import { FilterSelect } from './ui';

export function PracticeReport({
  view,
  initialExerciseId,
  embedded = false,
  onBack,
  onTool,
}: {
  view: BoardView;
  initialExerciseId?: string | null;
  embedded?: boolean;
  onBack?: () => void;
  onTool?: (action: 'back' | 'min' | 'close') => void;
}) {
  const [report, setReport] = useState<LessonReport | null>(null);
  const [exerciseId, setExerciseId] = useState<string>(initialExerciseId ?? '');
  const [mode, setMode] = useState<Mode>('question');
  const [detail, setDetail] = useState<number | null>(null);
  const [scoreTarget, setScoreTarget] = useState<ScoreTarget | null>(null);
  const [scores, setScores] = useState<Record<string, number>>({});
  const mainRef = useRef<HTMLElement>(null);
  const invoker = useRef<HTMLElement | null>(null);

  const statsRev = view.lesson?.statisticsRevision ?? 0;

  useEffect(() => {
    let active = true;
    void board.report().then((next) => {
      if (active) setReport(next);
    });
    return () => {
      active = false;
    };
  }, [statsRev, view.lesson?.lessonId]);

  const exercises = useMemo(() => report?.exercises ?? [], [report]);
  const items = useMemo(() => view.lesson?.items ?? [], [view.lesson]);

  const activeExercise = useMemo(() => {
    if (!exercises.length) return null;
    const found = exercises.find((ex) => ex.id === exerciseId);
    return found ?? exercises[exercises.length - 1];
  }, [exercises, exerciseId]);

  const adapted = useMemo(
    () => (activeExercise ? adaptExerciseReport(activeExercise, items) : null),
    [activeExercise, items],
  );

  const buckets = useMemo(
    () => (adapted && detail !== null ? makeRealDetailBuckets(adapted, detail) : []),
    [adapted, detail],
  );

  const handleReveal = useCallback(async (q: Question) => {
    if (!q.itemId) return;
    const ok = await run({ c: 'item.reveal', itemId: q.itemId, countLate: [] });
    if (ok) toast('已公布答案');
  }, []);

  const handleVoid = useCallback(async (q: Question) => {
    if (!q.itemId) return;
    const ok = await run({ c: 'item.void', itemId: q.itemId, reason: 'other' });
    if (ok) toast('已作废此题');
  }, []);

  const handleToCanvas = useCallback(async () => {
    await run({ c: 'window.open', kind: 'canvas' });
  }, []);

  const handleExportCsv = useCallback(() => {
    if (!adapted || adapted.questions.length === 0) return;
    const csv = buildReportCsv(adapted);
    const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
    const anchor = document.createElement('a');
    anchor.href = url;
    anchor.download = reportCsvFilename(adapted.title);
    anchor.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
    toast('已导出成绩单 CSV');
  }, [adapted]);

  const exerciseOptions = useMemo(
    () =>
      exercises.map((ex) => ({
        value: ex.id,
        label: ex.title?.trim() || `第 ${ex.number} 轮练习`,
      })),
    [exercises],
  );

  const handleTool = (action: 'back' | 'min' | 'close') => {
    if (onTool) {
      onTool(action);
      return;
    }
    if (action === 'back') onBack?.();
    else void run({ c: 'window.hide' });
  };

  return (
    <div className="flex h-full flex-col bg-background text-foreground">
      <main ref={mainRef} className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
        <div className="mx-auto max-w-[1480px] space-y-8 px-5 pt-6 pb-16 md:px-8 md:pt-8">
          {exerciseOptions.length > 1 && activeExercise && (
            <div className="flex flex-wrap items-center justify-between gap-4 rounded-[22px] border border-border bg-card px-5 py-3.5 shadow-card">
              <FilterSelect
                label="练习轮次"
                value={activeExercise.id}
                onChange={setExerciseId}
                options={exerciseOptions}
              />
              <span className="flex items-center gap-1.5 text-xs text-muted-foreground tabular-nums">
                <IconClock className="size-3.5" />
                {formatTimestamp(activeExercise.openedAt)}
              </span>
            </div>
          )}

          {adapted && adapted.questions.length > 0 ? (
            <>
              <Overview
                questions={adapted.questions}
                students={adapted.students}
                counts={adapted.counts}
                totalStudents={adapted.students.length}
              />
              {mode === 'question' && (
                <QuestionsView
                  questions={adapted.questions}
                  counts={adapted.counts}
                  scrollRoot={mainRef}
                  onDetail={(i, el) => {
                    invoker.current = el;
                    setDetail(i);
                  }}
                  renderActions={(q) => (
                    <div className="flex flex-wrap items-center gap-1.5">
                      {q.canReveal && (
                        <Button type="button" variant="secondary" onClick={() => void handleReveal(q)}>
                          <IconEye className="size-3.5" /> 公布答案
                        </Button>
                      )}
                      {q.revealed && (
                        <span className="inline-flex items-center gap-1 rounded-md bg-muted px-2.5 py-1 text-xs font-medium text-muted-foreground">
                          <IconCheckmark1 className="size-3.5 text-green-11" /> 已公布
                        </span>
                      )}
                      {q.canVoid && (
                        <Button type="button" variant="destructive" onClick={() => void handleVoid(q)}>
                          <IconTrash className="size-3.5" /> 作废
                        </Button>
                      )}
                      <Button type="button" variant="outline" onClick={() => void handleToCanvas()}>
                        <IconPencilLine className="size-3.5" /> 去画布讲解
                      </Button>
                    </div>
                  )}
                />
              )}
              {mode === 'student' && (
                <StudentView
                  students={adapted.students}
                  questions={adapted.questions}
                  onScore={(name) => setScoreTarget({ type: 'student', name })}
                  scores={scores}
                />
              )}
              {mode === 'group' && (
                <GroupView
                  students={adapted.students}
                  onScore={(name) => setScoreTarget({ type: 'group', name })}
                  scores={scores}
                />
              )}
            </>
          ) : (
            <div className="grid place-items-center rounded-[28px] border border-dashed border-border bg-card/60 py-24 text-center">
              <p className="text-base font-medium text-muted-foreground">暂无练习报告</p>
              <p className="mt-1.5 text-sm text-muted-foreground">发布并结束一次练习后，将在此生成完整班级报告</p>
            </div>
          )}
        </div>
      </main>

      {!embedded && (
        <Header
          title={adapted?.title ?? '练习报告'}
          mode={mode}
          modes={['question', 'group', 'student']}
          onMode={setMode}
          showBack={Boolean(onBack || onTool)}
          onTool={handleTool}
          actions={
            adapted && adapted.questions.length > 0 ? (
              <Button type="button" size="lg" variant="outline" onClick={handleExportCsv} className="mr-1">
                <IconFileText className="size-4" />
                导出成绩单
              </Button>
            ) : undefined
          }
        />
      )}

      {embedded && (
        <div className="flex items-center justify-center border-t border-border bg-slate-2/90 px-5 py-3 backdrop-blur-xl">
          <ToggleGroup
            type="single"
            variant="outline"
            size="lg"
            aria-label="查看方式"
            value={mode}
            onValueChange={(next) => {
              if (next === 'question' || next === 'group' || next === 'student') setMode(next);
            }}
          >
            {(
              [
                { m: 'question', label: '按题目查看' },
                { m: 'group', label: '按小组查看' },
                { m: 'student', label: '按学生查看' },
              ] as const
            ).map((t) => (
              <ToggleGroupItem key={t.m} value={t.m}>
                {t.label}
              </ToggleGroupItem>
            ))}
          </ToggleGroup>
        </div>
      )}

      <DetailDialog
        index={detail}
        question={adapted && detail !== null ? adapted.questions[detail] : undefined}
        counts={adapted && detail !== null ? adapted.counts[detail] : undefined}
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
        onConfirm={(delta, reason) => {
          if (!scoreTarget) return;
          setScores((prev) => ({ ...prev, [scoreTarget.name]: (prev[scoreTarget.name] ?? 0) + delta }));
          toast(`已为 ${scoreTarget.name} ${delta > 0 ? `+${delta}` : delta} 分${reason ? `（${reason}）` : ''}`);
          setScoreTarget(null);
        }}
      />
    </div>
  );
}
