import { Button } from '@/components/ui/button';

import { useState } from 'react';
import type { LessonView } from '../../../../shared/board-view';
import { run } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { Segmented, Sheet } from '../../design/components';
import { strings } from '../../strings';

export function TimerSheet({ onClose }: { readonly onClose: () => void }) {
  const [seconds, setSeconds] = useState('60');
  return (
    <Sheet
      title={strings.timerTool}
      size="md"
      onClose={onClose}
      footer={
        <div className="row grow">
          <Button
            variant="secondary"
            onClick={() => void run({ c: 'timer.set', seconds: null, label: null }).then(onClose)}
          >
            {strings.cancel}
          </Button>
          <span className="grow" />
          <Button
            variant="default"

            onClick={() => void run({ c: 'timer.set', seconds: Number(seconds), label: null }).then(onClose)}
          >
            {strings.timerTool}
          </Button>
        </div>
      }
    >
      <Segmented
        label={strings.timerTool}
        value={seconds}
        options={['30', '60', '120', '180', '300', '600'].map((s) => ({
          value: s,
          label: Number(s) >= 60 ? `${Number(s) / 60} 分钟` : `${s} 秒`,
        }))}
        onChange={setSeconds}
      />
    </Sheet>
  );
}

export function TimerBadge({ lesson, snapshotTime }: { readonly lesson: LessonView; readonly snapshotTime: number }) {
  const now = useNow({ snapshotTime });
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
    <Sheet
      title={strings.pick}
      size="md"
      onClose={onClose}
      footer={
        <div className="row grow">
          <Button variant="secondary" onClick={onClose}>
            关闭
          </Button>
          <Button
            variant="secondary"
            onClick={() => void run({ c: 'pick', fromHands: true })}
            disabled={lesson.counts.hands === 0}
          >
            {strings.pickFromHands}
          </Button>
          <span className="grow" />
          <Button variant="default" onClick={() => void run({ c: 'pick', fromHands: false })}>
            {strings.pick}
          </Button>
        </div>
      }
    >
      <div className="stage-center col pick">
        {fresh && pick !== null ? (
          <div className="display-text">{strings.pickResult(pick.seat, pick.name)}</div>
        ) : (
          <div className="class-text muted">…</div>
        )}
      </div>
    </Sheet>
  );
}
