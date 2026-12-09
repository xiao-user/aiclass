import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { BoardView, LessonReport } from '../../../../shared/board-view';
import { board, run, toast } from '@/api';
import { RawButton } from '@/components/ui/primitives';
import { IconCheckmark1, IconClock, IconEye, IconFileText, IconPencilLine, IconTrash } from '@/design/icons';
import DetailDialog from './DetailDialog';
import Header, { type Mode } from './Header';
import Overview from './Overview';
import QuestionsView from './QuestionsView';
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
    <div className="flex h-full flex-col bg-canvas text-ink">
      <main ref={mainRef} className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
        <div className="mx-auto max-w-[1480px] space-y-8 px-5 pt-6 pb-16 md:px-8 md:pt-8">
          {exerciseOptions.length > 1 && activeExercise && (
            <div className="flex flex-wrap items-center justify-between gap-4 rounded-[22px] border border-line bg-surface px-5 py-3.5 shadow-card">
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
                        <RawButton
                          type="button"
                          onClick={() => void handleReveal(q)}
                          className="flex items-center gap-1.5 rounded-full bg-correct-soft px-3.5 py-1.5 text-xs font-semibold text-correct transition hover:brightness-95"
                        >
                          <IconEye className="size-3.5" /> 公布答案
                        </RawButton>
                      )}
                      {q.revealed && (
                        <span className="inline-flex items-center gap-1 rounded-full bg-line-2 px-3 py-1.5 text-xs font-medium text-muted-foreground">
                          <IconCheckmark1 className="size-3.5 text-correct" /> 已公布
                        </span>
                      )}
                      {q.canVoid && (
                        <RawButton
                          type="button"
                          onClick={() => void handleVoid(q)}
                          className="flex items-center gap-1 rounded-full px-3 py-1.5 text-xs font-medium text-wrong transition hover:bg-wrong-soft"
                        >
                          <IconTrash className="size-3.5" /> 作废
                        </RawButton>
                      )}
                      <RawButton
                        type="button"
                        onClick={() => void handleToCanvas()}
                        className="flex items-center gap-1 rounded-full border border-line bg-surface px-3 py-1.5 text-xs font-medium text-ink-2 transition hover:border-faint hover:text-ink"
                      >
                        <IconPencilLine className="size-3.5" /> 去画布讲解
                      </RawButton>
                    </div>
                  )}
                />
              )}
              {mode === 'student' && <StudentView students={adapted.students} questions={adapted.questions} />}
            </>
          ) : (
            <div className="grid place-items-center rounded-[28px] border border-dashed border-line bg-surface/60 py-24 text-center">
              <p className="text-base font-medium text-ink-2">暂无练习报告</p>
              <p className="mt-1.5 text-sm text-muted-foreground">发布并结束一次练习后，将在此生成完整班级报告</p>
            </div>
          )}
        </div>
      </main>

      {!embedded && (
        <Header
          title={adapted?.title ?? '练习报告'}
          mode={mode}
          modes={['question', 'student']}
          onMode={setMode}
          showBack={Boolean(onBack || onTool)}
          onTool={handleTool}
          actions={
            adapted && adapted.questions.length > 0 ? (
              <RawButton
                type="button"
                onClick={handleExportCsv}
                className="mr-1 flex h-9 shrink-0 items-center gap-1.5 rounded-full border border-line bg-surface px-4 text-sm font-medium whitespace-nowrap text-ink-2 transition hover:border-faint hover:text-ink"
              >
                <IconFileText className="size-4" />
                导出成绩单
              </RawButton>
            ) : undefined
          }
        />
      )}

      {embedded && (
        <div className="flex items-center justify-center border-t border-line bg-paper/90 px-5 py-3 backdrop-blur-xl">
          <div
            role="tablist"
            aria-label="查看方式"
            className="flex rounded-full bg-line-2 p-1 ring-1 ring-line ring-inset"
          >
            {(
              [
                { m: 'question', label: '按题目查看' },
                { m: 'student', label: '按学生查看' },
              ] as const
            ).map((t) => (
              <RawButton
                key={t.m}
                type="button"
                role="tab"
                aria-selected={mode === t.m}
                onClick={() => setMode(t.m)}
                className={`rounded-full px-5 py-1.5 text-sm font-medium transition ${
                  mode === t.m ? 'bg-surface text-ink shadow-sm' : 'text-muted-foreground hover:text-ink'
                }`}
              >
                {t.label}
              </RawButton>
            ))}
          </div>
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
    </div>
  );
}
