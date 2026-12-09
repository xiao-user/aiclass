import { Button } from '@/components/ui/button';

import type { BuzzView } from '../../../../shared/board-view';
import { run } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { strings } from '../../strings';

export function BuzzerStage(props: { readonly buzz: BuzzView; readonly onDone: () => void }) {
  const now = useNow({ intervalMs: 100 });
  const { buzz } = props;
  const arming = buzz.phase !== 'closed' && now < buzz.armAt;
  return (
    <div className="stage-center col buzz">
      {buzz.phase !== 'closed' ? (
        <>
          <div className={`display-text buzz-${arming ? 'arming' : 'open'}`}>
            {arming ? strings.buzzArming : strings.buzzOpen}
          </div>

          {!arming && <div className="class-text muted">{formatSeconds(buzz.closesAt - now)}</div>}

          <Button variant="secondary" onClick={() => void run({ c: 'buzz.cancel' })}>
            {strings.cancel}
          </Button>
        </>
      ) : (
        <>
          <div className="display-text">
            {buzz.winner !== null
              ? strings.buzzWinner(buzz.winner.seat, buzz.winner.name)
              : buzz.outcome === 'cancelled'
                ? strings.buzzCancelled
                : strings.buzzNone}
          </div>

          <div className="row">
            <Button variant="secondary" onClick={() => void run({ c: 'buzz.open', excludeWinners: false })}>
              {strings.again}
            </Button>
            <Button variant="default" onClick={props.onDone}>
              {strings.next}
            </Button>
          </div>
        </>
      )}
    </div>
  );
}
