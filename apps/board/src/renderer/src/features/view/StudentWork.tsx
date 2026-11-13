// 看学生作答（M2，D 的 US-9）：只看这个学生当前的题、作答和草稿纸矢量笔迹，不是截屏；不落盘，关掉就停。
// 也可以把这份作答投到大屏（默认匿名，US-10），或者放到画布上批注。
import { Button } from '@heroui/react';
import { useEffect, useState } from 'react';
import type { LessonView, StudentTile, StudentWorkFrame } from '../../../../shared/board-view';
import { board, run } from '../../api';
import { Sheet } from '../../design/components';
import { strings } from '../../strings';
import { sendToCanvas } from '../canvas/inbox';
import { inkBounds, inkToSvg, strokeColor, strokePath } from '../canvas/teaching/ink';

export function InkView({ frame }: { readonly frame: StudentWorkFrame | null }) {
  const strokes = frame?.strokes ?? [];
  const box = inkBounds(strokes);
  return (
    <svg
      className="ink-view"
      viewBox={`${box.x} ${box.y} ${box.width} ${box.height}`}
      role="img"
      aria-label={strings.viewWork}
    >
      <rect x={box.x} y={box.y} width={box.width} height={box.height} fill="#fffdf6" />
      {strokes.map((stroke) => (
        <path
          key={stroke.id}
          d={strokePath(stroke.points)}
          fill="none"
          stroke={strokeColor(stroke.color)}
          strokeWidth={stroke.width}
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      ))}
    </svg>
  );
}

export function StudentWorkSheet(props: {
  readonly lesson: LessonView;
  readonly student: StudentTile;
  readonly onClose: () => void;
  /** 把这份笔迹放到画布上（画布页接着打开）。 */
  readonly onToCanvas: () => void;
}) {
  const [frame, setFrame] = useState<StudentWorkFrame | null>(null);
  const ref = props.student.ref;
  useEffect(() => {
    if (ref === null) return undefined;
    void run({ c: 'view.start', ref });
    const off = board.onStudentWork((next) => {
      if (next.ref === ref) setFrame(next);
    });
    return () => {
      off();
      void run({ c: 'view.stop' });
    };
  }, [ref]);
  const sharing = props.lesson.share?.seats.includes(props.student.seat) ?? false;
  return (
    <Sheet title={`${props.student.seat} ${props.student.name}`} onClose={props.onClose}>
      <div className="muted">{strings.viewingHint}</div>
      {frame?.draft !== null && frame?.draft !== undefined && <div className="class-text">{frame.draft}</div>}
      <InkView frame={frame} />
      <div className="row">
        <span className="grow" />
        {(frame?.strokes.length ?? 0) > 0 && (
          <Button
            onPress={() => {
              sendToCanvas(inkToSvg(frame?.strokes ?? []));
              props.onToCanvas();
            }}
            variant="tertiary"
          >
            {strings.toCanvas}
          </Button>
        )}
        {sharing ? (
          <Button onPress={() => void run({ c: 'share.stop' })} variant="tertiary">
            {strings.stopShare}
          </Button>
        ) : (
          ref !== null && (
            <Button variant="primary" onPress={() => void run({ c: 'share.start', refs: [ref], anonymous: true })}>
              {strings.share}（{strings.anonymous}）
            </Button>
          )
        )}
      </div>
    </Sheet>
  );
}
