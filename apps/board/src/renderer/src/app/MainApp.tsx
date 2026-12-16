import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { IconQrCode, IconSparkles, IconStop, IconUserAdd, IconZap } from '@/design/icons';

import { Suspense, lazy, useState } from 'react';
import type { BoardView, StudentTile } from '../../../shared/board-view';
import { run, useBoardView } from '../api';
import { Sheet as Panel } from '../design/components';
import { WindowControls } from '../design/WindowControls';
import { strings } from '../strings';
import { JoinCodeSheet, JoinPanel } from '../features/lesson/JoinPanel';
import { RosterEditor, StartLesson } from '../features/lesson/StartLesson';
import { PickSheet, TimerBadge } from '../features/tools/Tools';
import { stageOf } from './stage';

const BuzzerStage = lazy(() => import('../features/buzzer/BuzzerStage').then((m) => ({ default: m.BuzzerStage })));
const PracticeReport = lazy(() =>
  import('../features/practice/PracticeReport').then((m) => ({ default: m.PracticeReport })),
);
const StudentWorkSheet = lazy(() =>
  import('../features/view/StudentWork').then((m) => ({ default: m.StudentWorkSheet })),
);

type Sheet =
  | { kind: 'pick' | 'report' | 'setup' | 'join-code' | 'roster' | 'end-confirm' }
  | { kind: 'student'; seat: string }
  | null;

export function MainApp() {
  const view = useBoardView();
  if (view === null) return null;
  const lessonId = view.lesson?.lessonId ?? 'scratch';
  return <LessonApp key={`${lessonId}:${view.lesson?.ended ?? false}`} view={view} />;
}

function LessonApp({ view }: { readonly view: BoardView }) {
  const [sheet, setSheet] = useState<Sheet>(null);
  const [dismissedBuzzes, setDismissedBuzzes] = useState<ReadonlySet<string>>(new Set());
  const stage = stageOf(view, dismissedBuzzes);
  const lesson = view.lesson;
  const live = lesson !== null && !lesson.ended;
  const showClassroomOverview = live && stage.kind !== 'buzz';
  const busy = stage.kind === 'open' || stage.kind === 'buzz';
  const openStudent = (student: StudentTile) => setSheet({ kind: 'student', seat: student.seat });
  const sheetStudent = sheet?.kind === 'student' ? lesson?.students.find((s) => s.seat === sheet.seat) : undefined;
  const connection = view.classroomConnection;

  return (
    <div className="app teaching-app classroom-app">
      <header className="topbar">
        <h1 className="topbar-title grow">{lesson?.title || view.roster.className || '云课堂'}</h1>
        {connection && (
          <Badge variant={connection === 'connected' ? 'secondary' : 'warning'} role="status">
            {
              {
                connected: '云课堂实时已连',
                connecting: '正在连接云课堂',
                offline: '云课堂连接中断',
                unauthorized: '云课堂教师凭据无效',
              }[connection]
            }
          </Badge>
        )}
        {live && (
          <>
            {lesson.counts.hands > 0 && <Badge variant="default">{strings.hands(lesson.counts.hands)}</Badge>}

            <Badge variant={lesson.screenTime.overLimit ? 'warning' : 'secondary'}>
              {lesson.screenTime.overLimit
                ? strings.screenOver
                : strings.screenTime(Math.round(lesson.screenTime.medianActiveMs / 60000))}
            </Badge>

            {lesson.counts.stuck > 0 && <Badge variant="warning">{strings.stuckCount(lesson.counts.stuck)}</Badge>}

            {!showClassroomOverview && (
              <span className="muted">{strings.joined(lesson.counts.joined, lesson.counts.roster)}</span>
            )}
          </>
        )}
      </header>

      <main className="stage">
        {stage.kind === 'start' && <StartLesson view={view} />}
        {lesson?.ended && (
          <div className="mx-auto mt-4 flex max-w-[920px] justify-center">
            <Button variant="secondary" size="lg" className="rounded-full" onClick={() => setSheet({ kind: 'report' })}>
              {strings.report}
            </Button>
          </div>
        )}
        {live &&
          (stage.kind !== 'buzz' ? (
            <JoinPanel
              lesson={lesson}
              onOpenStudent={openStudent}
              onOpenJoinCode={() => setSheet({ kind: 'join-code' })}
            />
          ) : (
            lesson.buzz !== null && (
              <Suspense fallback={null}>
                <BuzzerStage
                  buzz={lesson.buzz}
                  onDone={() => setDismissedBuzzes(new Set([...dismissedBuzzes, lesson.buzz!.buzzId]))}
                />
              </Suspense>
            )
          ))}
        {live && <TimerBadge lesson={lesson} snapshotTime={view.now} />}
      </main>

      <footer className="bottom-dock window-footer">
        <nav className="tools" aria-label="授课工具">
          {showClassroomOverview && (
            <>
              <Button
                variant={lesson.counts.joined < lesson.counts.roster ? 'default' : 'secondary'}
                size="lg"
                className="rounded-full"
                aria-haspopup="dialog"
                onClick={() => setSheet({ kind: 'join-code' })}
              >
                <IconQrCode data-icon="inline-start" aria-hidden="true" />
                口令/扫码
              </Button>
              <Button
                variant="secondary"
                size="lg"
                className="rounded-full"
                aria-haspopup="dialog"
                onClick={() => setSheet({ kind: 'roster' })}
              >
                <IconUserAdd data-icon="inline-start" aria-hidden="true" />
                名册
              </Button>
              <Button
                size="lg"
                variant={lesson.focus.mode === 'locked' ? 'default' : 'secondary'}
                className="rounded-full"
                onClick={() =>
                  void run({
                    c: 'focus.set',
                    mode: lesson.focus.mode === 'locked' ? 'free' : 'locked',
                    message: null,
                  })
                }
              >
                {lesson.focus.mode === 'locked' ? strings.freeScreens : strings.lockScreens}
              </Button>
              <Button size="lg" variant="secondary" className="rounded-full" onClick={() => setSheet({ kind: 'pick' })}>
                <IconSparkles data-icon="inline-start" aria-hidden="true" />
                {strings.pick}
              </Button>
              <Button
                size="lg"
                variant="secondary"
                className="rounded-full"
                onClick={() => void run({ c: 'buzz.open', excludeWinners: false })}
                disabled={busy}
              >
                <IconZap data-icon="inline-start" aria-hidden="true" />
                {strings.buzz}
              </Button>
            </>
          )}

          <Button
            size="lg"
            variant="secondary"
            className="rounded-full"
            onClick={() => void run({ c: 'window.open', kind: 'quiz' })}
          >
            随堂测练
          </Button>

          <Button
            size="lg"
            variant="secondary"
            className="rounded-full"
            onClick={() => void run({ c: 'window.open', kind: 'interactive' })}
          >
            互动答题
          </Button>

          <Button
            size="lg"
            variant="secondary"
            className="rounded-full"
            onClick={() => void run({ c: 'window.open', kind: 'canvas' })}
          >
            画布
          </Button>

          <Button
            size="lg"
            variant="secondary"
            className="rounded-full"
            onClick={() => void run({ c: 'window.open', kind: 'timer' })}
          >
            {strings.timerTool}
          </Button>

          {live && (
            <Button
              size="lg"
              variant="secondary"
              className="rounded-full"
              onClick={() => setSheet({ kind: 'end-confirm' })}
            >
              <IconStop data-icon="inline-start" aria-hidden="true" />
              下课
            </Button>
          )}
        </nav>
        <WindowControls view={view} />
      </footer>

      {sheet?.kind === 'join-code' && live && <JoinCodeSheet lesson={lesson} onClose={() => setSheet(null)} />}
      {sheet?.kind === 'roster' && live && (
        <RosterEditor roster={view.roster} allowClassEdit={false} onClose={() => setSheet(null)} />
      )}
      {sheet?.kind === 'pick' && live && <PickSheet lesson={lesson} onClose={() => setSheet(null)} />}
      {sheet?.kind === 'end-confirm' && live && (
        <Panel
          title="确认结束本节课堂？"
          size="md"
          onClose={() => setSheet(null)}
          footer={
            <>
              <Button variant="secondary" onClick={() => setSheet(null)}>
                取消
              </Button>
              <Button
                variant="destructive"
                onClick={() => {
                  void run({ c: 'lesson.end' }).then((ok) => {
                    if (ok) setSheet(null);
                  });
                }}
              >
                确认下课
              </Button>
            </>
          }
        >
          <p className="text-sm text-muted-foreground">下课后将断开学生实时连接并保存本节作答记录。</p>
        </Panel>
      )}
      {sheet?.kind === 'setup' && (
        <Panel title="课堂设置" onClose={() => setSheet(null)}>
          <StartLesson view={view} />
        </Panel>
      )}
      {sheet?.kind === 'report' && (
        <Panel title="课堂练习报告" onClose={() => setSheet(null)}>
          <div className="h-[min(78dvh,760px)] overflow-hidden rounded-2xl border border-border">
            <Suspense fallback={null}>
              <PracticeReport view={view} embedded onBack={() => setSheet(null)} />
            </Suspense>
          </div>
        </Panel>
      )}
      {sheetStudent !== undefined && live && (
        <Suspense fallback={null}>
          <StudentWorkSheet
            key={`${lesson.lessonId}:${sheetStudent.ref ?? sheetStudent.seat}`}
            lesson={lesson}
            student={sheetStudent}
            onClose={() => setSheet(null)}
            onToCanvas={() => setSheet(null)}
          />
        </Suspense>
      )}
    </div>
  );
}
