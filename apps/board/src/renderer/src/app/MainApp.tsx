import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { IconQrCode, IconUserAdd } from '@/design/icons';

import { lazy, Suspense, useState } from 'react';
import type { BoardView, StudentTile } from '../../../shared/board-view';
import { captureScreen, run, useBoardView } from '../api';
import { Sheet as Panel } from '../design/components';
import { WindowControls } from '../design/WindowControls';
import { strings } from '../strings';
import { BuzzerStage } from '../features/buzzer/BuzzerStage';
import { OpenStage, ResultActions, ResultStage } from '../features/check/ItemStage';
import { JoinCodeSheet, JoinPanel } from '../features/lesson/JoinPanel';
import { RosterEditor, StartLesson } from '../features/lesson/StartLesson';
import { ReportSheet } from '../features/report/Report';
const ExerciseStatisticsSheet = lazy(() =>
  import('../features/report/ExerciseStatistics').then((module) => ({ default: module.ExerciseStatisticsSheet })),
);
import { PickSheet, TimerBadge } from '../features/tools/Tools';
import { StudentWorkSheet } from '../features/view/StudentWork';
import { stageOf } from './stage';

type Sheet =
  | { kind: 'pick' | 'report' | 'setup' | 'statistics' | 'join-code' | 'roster' }
  | { kind: 'student'; seat: string }
  | null;
type Surface = 'classroom' | 'practice';
export function MainApp({ surface = 'classroom' }: { readonly surface?: Surface }) {
  const view = useBoardView();
  if (view === null) return null;
  return (
    <LessonApp
      key={`${view.lesson?.lessonId ?? 'scratch'}:${view.lesson?.ended ?? false}`}
      view={view}
      surface={surface}
    />
  );
}
function LessonApp({ view, surface }: { readonly view: BoardView; readonly surface: Surface }) {
  const [sheet, setSheet] = useState<Sheet>(null);
  const [more, setMore] = useState(false);
  const [dismissedItems, setDismissedItems] = useState<ReadonlySet<string>>(new Set());
  const [dismissedBuzzes, setDismissedBuzzes] = useState<ReadonlySet<string>>(new Set());
  const [review, setReview] = useState<{ itemId: string; latestItemId: string | undefined } | null>(null);
  const stage = stageOf(view, { items: dismissedItems, buzzes: dismissedBuzzes }, surface);
  const lesson = view.lesson;
  const live = lesson !== null && !lesson.ended;
  const practice = surface === 'practice';
  const showClassroomOverview = !practice && live && stage.kind !== 'buzz';
  const busy = stage.kind === 'open' || stage.kind === 'buzz';
  const openStudent = (student: StudentTile) => setSheet({ kind: 'student', seat: student.seat });
  const sheetStudent = sheet?.kind === 'student' ? lesson?.students.find((s) => s.seat === sheet.seat) : undefined;
  const controls = <WindowControls view={view} />;
  const reviewItem = lesson?.items.find(
    (item) =>
      item.itemId === review?.itemId &&
      review.latestItemId === lesson.items.at(-1)?.itemId &&
      (item.status === 'closed' || item.status === 'revealed'),
  );
  const resultItem = reviewItem ?? (stage.kind === 'result' ? stage.item : undefined);
  return (
    <div className={`app teaching-app${practice ? ' practice-app' : ' classroom-app'}`}>
      <header className="topbar">
        <h1 className="topbar-title grow">{practice ? '答题' : lesson?.title || view.roster.className || '课堂'}</h1>
        {live && (
          <>
            {lesson.counts.hands > 0 && <Badge variant="default">{strings.hands(lesson.counts.hands)}</Badge>}

            {!practice && (
              <Badge variant={lesson.screenTime.overLimit ? 'warning' : 'secondary'}>
                {lesson.screenTime.overLimit
                  ? strings.screenOver
                  : strings.screenTime(Math.round(lesson.screenTime.medianActiveMs / 60000))}
              </Badge>
            )}

            {lesson.counts.stuck > 0 && <Badge variant="warning">{strings.stuckCount(lesson.counts.stuck)}</Badge>}

            {!showClassroomOverview && (
              <span className="muted">{strings.joined(lesson.counts.joined, lesson.counts.roster)}</span>
            )}
          </>
        )}
      </header>
      <main className="stage">
        {!practice && stage.kind === 'start' && <StartLesson view={view} />}
        {!practice && lesson?.ended && (
          <Button variant="secondary" onClick={() => setSheet({ kind: 'report' })}>
            {strings.report}
          </Button>
        )}
        {!practice &&
          live &&
          (stage.kind !== 'buzz' ? (
            <JoinPanel lesson={lesson} onOpenStudent={openStudent} />
          ) : (
            lesson.buzz !== null && (
              <BuzzerStage
                buzz={lesson.buzz}
                onDone={() => setDismissedBuzzes(new Set([...dismissedBuzzes, lesson.buzz!.buzzId]))}
              />
            )
          ))}
        {practice && !live && (
          <div className="stage-center col">
            <div className="class-text">课前备题</div>
            {(view.prepared?.drafts.length ?? 0) > 0 && <span>已准备 {view.prepared!.drafts.length} 道题</span>}
            <Button variant="default" onClick={() => void run({ c: 'window.open', kind: 'classroom' })}>
              打开课堂
            </Button>
          </div>
        )}
        {practice && live && !reviewItem && stage.kind === 'open' && <OpenStage lesson={lesson} items={stage.items} />}
        {practice && live && resultItem && <ResultStage item={resultItem} />}
        {practice && live && !reviewItem && (stage.kind === 'join' || stage.kind === 'buzz') && (
          <div className="stage-center col">
            <div className="class-text">{stage.kind === 'buzz' ? '抢答进行中' : '准备出题'}</div>
          </div>
        )}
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
          {practice ? (
            <>
              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'prepared.review' })}>
                {strings.practiceSet}
              </Button>

              <Button size="lg" variant="secondary" onClick={() => setSheet({ kind: 'statistics' })}>
                练习统计
              </Button>

              <Button size="lg" variant="secondary" onClick={() => void captureScreen()}>
                {strings.captureAdd}
              </Button>

              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'canvas' })}>
                画布
              </Button>

              {live && resultItem && (
                <ResultActions
                  key={resultItem.itemId}
                  item={resultItem}
                  onDone={() => {
                    setDismissedItems(new Set([...dismissedItems, resultItem.itemId]));
                    setReview(null);
                  }}
                />
              )}

              {live && !resultItem && stage.kind === 'open' && (
                <Button size="lg" variant="default" onClick={() => void run({ c: 'items.close' })}>
                  收卷
                </Button>
              )}
            </>
          ) : (
            <>
              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'prepared.review' })}>
                备课
              </Button>

              <Button size="lg" variant="secondary" onClick={() => setSheet({ kind: 'setup' })}>
                课堂设置
              </Button>

              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'practice' })}>
                答题
              </Button>

              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'canvas' })}>
                画布
              </Button>

              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'timer' })}>
                {strings.timerTool}
              </Button>

              <Button
                size="lg"
                variant="secondary"
                aria-expanded={more}
                onClick={() => setMore(!more)}
                disabled={!live}
              >
                更多
              </Button>
            </>
          )}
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
        {controls}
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
      {sheet?.kind === 'report' && <ReportSheet onClose={() => setSheet(null)} />}
      {sheet?.kind === 'statistics' && (
        <Suspense
          fallback={
            <Panel title="练习统计" onClose={() => setSheet(null)}>
              <div role="status">正在读取统计…</div>
            </Panel>
          }
        >
          <ExerciseStatisticsSheet
            onClose={() => setSheet(null)}
            onReview={(itemId) => {
              setReview({ itemId, latestItemId: lesson?.items.at(-1)?.itemId });
              setSheet(null);
            }}
          />
        </Suspense>
      )}
      {sheetStudent !== undefined && live && (
        <StudentWorkSheet
          lesson={lesson}
          student={sheetStudent}
          onClose={() => setSheet(null)}
          onToCanvas={() => setSheet(null)}
        />
      )}
    </div>
  );
}
