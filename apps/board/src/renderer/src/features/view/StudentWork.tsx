import { Button } from '@/components/ui/button';

import { useEffect, useState } from 'react';
import type { LessonView, StudentTile, StudentWorkFrame } from '../../../../shared/board-view';
import { board, run, toast } from '../../api';
import { Sheet } from '../../design/components';
import { strings } from '../../strings';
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
    <Sheet
      title={`${props.student.seat} ${props.student.name}`}
      onClose={props.onClose}
      footer={
        <div className="row grow">
          <Button variant="secondary" onClick={props.onClose}>
            关闭
          </Button>
          <span className="grow" />
          {(frame?.strokes.length ?? 0) > 0 && (
            <Button
              variant="secondary"
              onClick={() => {
                void board.canvasSend(props.lesson.lessonId, inkToSvg(frame?.strokes ?? [])).then(
                  (result) => {
                    if (result.ok) props.onToCanvas();
                    else toast(result.error);
                  },
                  (error: unknown) => {
                    console.error('[student work to canvas]', error);
                    toast('无法把学生作答放到画布，请重试');
                  },
                );
              }}
            >
              {strings.toCanvas}
            </Button>
          )}
          {sharing ? (
            <Button variant="secondary" onClick={() => void run({ c: 'share.stop' })}>
              {strings.stopShare}
            </Button>
          ) : (
            ref !== null && (
              <Button variant="default" onClick={() => void run({ c: 'share.start', refs: [ref], anonymous: true })}>
                {strings.share}（{strings.anonymous}）
              </Button>
            )
          )}
        </div>
      }
    >
      <div className="muted">{strings.viewingHint}</div>
      {frame?.draft !== null && frame?.draft !== undefined && <div className="class-text">{frame.draft}</div>}
      <InkView frame={frame} />
    </Sheet>
  );
}
