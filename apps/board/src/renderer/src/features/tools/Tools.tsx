// 小工具：计时（大屏的钟为准，学生端同步显示）、随机点名（只从在线的人里抽；可以只从举手的人里抽）。
import { Button } from '@heroui/react';
import { useState } from 'react';
import type { LessonView } from '../../../../shared/board-view';
import { run } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { Segmented, Sheet } from '../../design/components';
import { strings } from '../../strings';

export function TimerSheet({ onClose }: { readonly onClose: () => void }) {
  const [seconds, setSeconds] = useState('60');
  return (
    <Sheet title={strings.timerTool} size="md" onClose={onClose}>
      <Segmented
        label={strings.timerTool}
        value={seconds}
        options={['30', '60', '120', '180', '300', '600'].map((s) => ({
          value: s,
          label: Number(s) >= 60 ? `${Number(s) / 60} 分钟` : `${s} 秒`,
        }))}
        onChange={setSeconds}
      />
      <div className="row">
        <Button
          onPress={() => void run({ c: 'timer.set', seconds: null, label: null }).then(onClose)}
          variant="tertiary"
        >
          {strings.cancel}
        </Button>
        <span className="grow" />
        <Button
          variant="primary"

          onPress={() => void run({ c: 'timer.set', seconds: Number(seconds), label: null }).then(onClose)}
          className="btn-wide"
        >
          {strings.timerTool}
        </Button>
      </div>
    </Sheet>
  );
}

/** 计时的大字（全班看得见），到点后停在 0 几秒再消失。 */
export function TimerBadge({ lesson }: { readonly lesson: LessonView }) {
  const now = useNow();
  const endsAt = lesson.timer?.endsAt ?? null;
  if (endsAt === null || now > endsAt + 5000) return null;
  return (
    <div className={`timer-badge class-text${now >= endsAt ? ' timer-done' : ''}`}>{formatSeconds(endsAt - now)}</div>
  );
}

export function PickSheet({ lesson, onClose }: { readonly lesson: LessonView; readonly onClose: () => void }) {
  const [shownAt] = useState(() => Date.now());
  const pick = lesson.lastPick;
  const fresh = pick !== null && pick.at >= shownAt - 1000;
  return (
    <Sheet title={strings.pick} size="md" onClose={onClose}>
      <div className="stage-center col pick">
        {fresh && pick !== null ? (
          <div className="display-text">{strings.pickResult(pick.seat, pick.name)}</div>
        ) : (
          <div className="class-text muted">…</div>
        )}
      </div>
      <div className="row">
        <Button
          isDisabled={lesson.counts.hands === 0}
          onPress={() => void run({ c: 'pick', fromHands: true })}
          variant="tertiary"
        >
          {strings.pickFromHands}
        </Button>
        <span className="grow" />
        <Button variant="primary" onPress={() => void run({ c: 'pick', fromHands: false })} className="btn-wide">
          {strings.pick}
        </Button>
      </div>
    </Sheet>
  );
}
