import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { IconQrCode, IconUserAdd } from '@/design/icons';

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

type Sheet = { kind: 'pick' | 'report' | 'setup' | 'join-code' | 'roster' } | { kind: 'student'; seat: string } | null;
export function MainApp() {
  const view = useBoardView();
  if (view === null) return null;
  const lessonId = view.lesson?.lessonId ?? 'scratch';
  return <LessonApp key={`${lessonId}:${view.lesson?.ended ?? false}`} view={view} />;
}

function LessonApp({ view }: { readonly view: BoardView }) {
  const [sheet, setSheet] = useState<Sheet>(null);
  const [more, setMore] = useState(false);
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
        <h1 className="topbar-title grow">{lesson?.title || view.roster.className || '课堂'}</h1>
        {connection && (
          <Badge variant={connection === 'connected' ? 'secondary' : 'warning'} role="status">
            {
              {
                connected: '云课堂',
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
          <Button variant="secondary" onClick={() => setSheet({ kind: 'report' })}>
            {strings.report}
          </Button>
        )}
        {live &&
          (stage.kind !== 'buzz' ? (
            <JoinPanel lesson={lesson} onOpenStudent={openStudent} />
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
        {showClassroomOverview && (
          <div className="classroom-join-actions" role="group" aria-label="入班操作">
            <Button
              variant={lesson.counts.roster === 0 ? 'default' : 'secondary'}
              size="lg"
              aria-haspopup="dialog"
              onClick={() => setSheet({ kind: 'roster' })}
            >
              <IconUserAdd data-icon="inline-start" aria-hidden="true" />
              补充学生
            </Button>
            <Button
              variant={lesson.counts.joined < lesson.counts.roster ? 'default' : 'secondary'}
              size="lg"
              aria-haspopup="dialog"
              onClick={() => setSheet({ kind: 'join-code' })}
            >
              <IconQrCode data-icon="inline-start" aria-hidden="true" />
              扫码补充
            </Button>
          </div>
        )}
        <nav className="tools" aria-label="授课工具">
          <Button size="lg" variant="secondary" onClick={() => setSheet({ kind: 'setup' })}>
            课堂设置
          </Button>

          <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'quiz' })}>
            随堂测练
          </Button>

          <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'interactive' })}>
            互动答题
          </Button>

          <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'canvas' })}>
            画布
          </Button>

          <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'timer' })}>
            {strings.timerTool}
          </Button>

          <Button size="lg" variant="secondary" aria-expanded={more} onClick={() => setMore(!more)} disabled={!live}>
            更多
          </Button>
          {more && live && (
            <div className="tools-more">
              <Button
                size="lg"
                variant="ghost"
                onClick={() => void run({ c: 'buzz.open', excludeWinners: false })}
                disabled={busy}
              >
                {strings.buzz}
              </Button>
              <Button size="lg" variant="ghost" onClick={() => setSheet({ kind: 'pick' })}>
                {strings.pick}
              </Button>
              <Button size="lg" variant="ghost" onClick={() => setSheet({ kind: 'report' })}>
                {strings.report}
              </Button>
              <Button
                size="lg"
                variant="ghost"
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
            </div>
          )}
        </nav>
        <WindowControls view={view} />
      </footer>
      {sheet?.kind === 'join-code' && live && <JoinCodeSheet lesson={lesson} onClose={() => setSheet(null)} />}
      {sheet?.kind === 'roster' && live && (
        <RosterEditor roster={view.roster} allowClassEdit={false} onClose={() => setSheet(null)} />
      )}
      {sheet?.kind === 'pick' && live && <PickSheet lesson={lesson} onClose={() => setSheet(null)} />}
      {sheet?.kind === 'setup' && (
        <Panel title="课堂设置" onClose={() => setSheet(null)}>
          <StartLesson view={view} />
        </Panel>
      )}
      {sheet?.kind === 'report' && (
        <Panel title="课堂练习报告" onClose={() => setSheet(null)}>
          <div className="h-[min(78dvh,760px)] overflow-hidden rounded-2xl border border-line">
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
