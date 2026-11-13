// 主窗口：中间是当前这一屏（由 stageOf 决定），左右两侧各一列工具（老师站哪边都够得着，D 第 5.3 节）。
import { Button, Chip } from '@heroui/react';
import { useState } from 'react';
import type { LessonView, StudentTile } from '../../../shared/board-view';
import { run, useBoardView } from '../api';
import { ToastHost } from '../design/components';
import { strings } from '../strings';
import { BuzzerStage } from '../features/buzzer/BuzzerStage';
import { Composer } from '../features/check/Composer';
import { OpenStage, ResultStage } from '../features/check/ItemStage';
import { JoinPanel } from '../features/lesson/JoinPanel';
import { StartLesson } from '../features/lesson/StartLesson';
import { ReportSheet } from '../features/report/Report';
import { PickSheet, TimerBadge, TimerSheet } from '../features/tools/Tools';
import { StudentWorkSheet } from '../features/view/StudentWork';
import { CanvasBoard } from '../features/canvas/CanvasBoard';
import { stageOf } from './stage';

type Sheet =
  | { kind: 'check' | 'set'; figure?: string }
  | { kind: 'timer' }
  | { kind: 'pick' }
  | { kind: 'report' }
  | { kind: 'student'; seat: string }
  | null;

function Tools(props: {
  readonly lesson: LessonView;
  readonly busy: boolean;
  readonly open: (sheet: Sheet) => void;
  readonly canvas: () => void;
}) {
  const { lesson, busy } = props;
  return (
    <nav className="tools" aria-label="tools">
      <Button fullWidth size="lg" isDisabled={busy} onPress={() => props.open({ kind: 'check' })} variant="tertiary">
        {strings.checkClass}
      </Button>
      <Button fullWidth size="lg" isDisabled={busy} onPress={() => props.open({ kind: 'set' })} variant="tertiary">
        {strings.practiceSet}
      </Button>
      <Button
        fullWidth
        size="lg"
        isDisabled={busy}
        onPress={() => void run({ c: 'buzz.open', excludeWinners: false })}
        variant="tertiary"
      >
        {strings.buzz}
      </Button>
      <Button fullWidth size="lg" onPress={() => props.open({ kind: 'timer' })} variant="tertiary">
        {strings.timerTool}
      </Button>
      <Button fullWidth size="lg" onPress={() => props.open({ kind: 'pick' })} variant="tertiary">
        {strings.pick}
      </Button>
      <Button fullWidth size="lg" onPress={props.canvas} variant="tertiary">
        {strings.canvas}
      </Button>
      <Button fullWidth size="lg" onPress={() => props.open({ kind: 'report' })} variant="tertiary">
        {strings.report}
      </Button>
      <Button
        fullWidth
        size="lg"
        onPress={() =>
          void run({ c: 'focus.set', mode: lesson.focus.mode === 'locked' ? 'free' : 'locked', message: null })
        }
        variant="tertiary"
      >
        {lesson.focus.mode === 'locked' ? strings.freeScreens : strings.lockScreens}
      </Button>
      <Button fullWidth size="lg" onPress={() => void run({ c: 'window.mode', mode: 'toolbar' })} variant="tertiary">
        {strings.toolbarMode}
      </Button>
    </nav>
  );
}

export function MainApp() {
  const view = useBoardView();
  const [sheet, setSheet] = useState<Sheet>(null);
  const [canvas, setCanvas] = useState(false);
  const [dismissedItems, setDismissedItems] = useState<ReadonlySet<string>>(new Set());
  const [dismissedBuzzes, setDismissedBuzzes] = useState<ReadonlySet<string>>(new Set());
  const [handledCapture, setHandledCapture] = useState(() => Date.now());
  if (view === null) return null;
  const stage = stageOf(view, { items: dismissedItems, buzzes: dismissedBuzzes });
  const lesson = view.lesson;
  const openStudent = (student: StudentTile) => setSheet({ kind: 'student', seat: student.seat });
  const sheetStudent = sheet?.kind === 'student' ? lesson?.students.find((s) => s.seat === sheet.seat) : undefined;
  const busy = stage.kind === 'open' || stage.kind === 'buzz';
  // 工具条截了屏：展开后直接拿这张图出题
  const capture = view.lastCapture;
  const composer =
    sheet?.kind === 'check' || sheet?.kind === 'set'
      ? { mode: sheet.kind, figure: sheet.figure ?? null }
      : sheet === null && capture !== null && capture.at > handledCapture
        ? { mode: 'check' as const, figure: capture.url }
        : null;

  if (canvas && lesson !== null && !lesson.ended) {
    return (
      <>
        <CanvasBoard lesson={lesson} onExit={() => setCanvas(false)} />
        <ToastHost />
      </>
    );
  }

  return (
    <div className="app">
      <header className="topbar row">
        <span className="topbar-title grow">{lesson?.title ?? view.roster.className ?? strings.appName}</span>
        {lesson !== null && !lesson.ended && (
          <>
            {lesson.counts.hands > 0 && (
              <Chip color="accent" variant="soft" size="lg">
                {strings.hands(lesson.counts.hands)}
              </Chip>
            )}
            {lesson.counts.stuck > 0 && (
              <Chip color="warning" variant="soft" size="lg">
                {strings.stuckCount(lesson.counts.stuck)}
              </Chip>
            )}
            <Chip color={lesson.screenTime.overLimit ? 'warning' : 'default'} variant="soft" size="lg">
              {lesson.screenTime.overLimit
                ? strings.screenOver
                : strings.screenTime(Math.round(lesson.screenTime.medianActiveMs / 60000))}
            </Chip>
            <span className="muted">{strings.joined(lesson.counts.online, lesson.counts.roster)}</span>
            <Button onPress={() => void run({ c: 'lesson.end' })} variant="tertiary">
              {strings.end}
            </Button>
          </>
        )}
      </header>
      <div className="body">
        {lesson !== null && !lesson.ended && (
          <Tools lesson={lesson} busy={busy} open={setSheet} canvas={() => setCanvas(true)} />
        )}
        <main className="stage">
          {stage.kind === 'start' && <StartLesson view={view} />}
          {stage.kind === 'join' && lesson !== null && <JoinPanel lesson={lesson} onOpenStudent={openStudent} />}
          {stage.kind === 'open' && lesson !== null && <OpenStage lesson={lesson} items={stage.items} />}
          {stage.kind === 'result' && lesson !== null && (
            <ResultStage
              lesson={lesson}
              item={stage.item}
              onDone={() => setDismissedItems(new Set([...dismissedItems, stage.item.itemId]))}
            />
          )}
          {stage.kind === 'buzz' && lesson?.buzz != null && (
            <BuzzerStage
              buzz={lesson.buzz}
              onDone={() => setDismissedBuzzes(new Set([...dismissedBuzzes, lesson.buzz!.buzzId]))}
            />
          )}
          {lesson !== null && !lesson.ended && <TimerBadge lesson={lesson} />}
        </main>
        {lesson !== null && !lesson.ended && (
          <Tools lesson={lesson} busy={busy} open={setSheet} canvas={() => setCanvas(true)} />
        )}
      </div>
      {composer !== null && (
        <Composer
          mode={composer.mode}
          initialFigure={composer.figure}
          onClose={() => {
            setHandledCapture(Date.now());
            setSheet(null);
          }}
        />
      )}
      {sheet?.kind === 'timer' && <TimerSheet onClose={() => setSheet(null)} />}
      {sheet?.kind === 'pick' && lesson !== null && <PickSheet lesson={lesson} onClose={() => setSheet(null)} />}
      {sheet?.kind === 'report' && <ReportSheet onClose={() => setSheet(null)} />}
      {sheetStudent !== undefined && lesson !== null && (
        <StudentWorkSheet
          lesson={lesson}
          student={sheetStudent}
          onClose={() => setSheet(null)}
          onToCanvas={() => {
            setSheet(null);
            setCanvas(true);
          }}
        />
      )}
      <ToastHost />
    </div>
  );
}
