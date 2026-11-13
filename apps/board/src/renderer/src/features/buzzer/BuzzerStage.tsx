// 抢答：准备（倒计时）→ 抢！→ 抢到的人（大字，全班看得见）。不计分、不排行（D 的 US-16）。
import { Button } from '@heroui/react';
import type { BuzzView } from '../../../../shared/board-view';
import { run } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { strings } from '../../strings';

export function BuzzerStage(props: { readonly buzz: BuzzView; readonly onDone: () => void }) {
  const now = useNow(100);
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
          <Button onPress={() => void run({ c: 'buzz.cancel' })} variant="tertiary">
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
            <Button onPress={() => void run({ c: 'buzz.open', excludeWinners: false })} variant="tertiary">
              {strings.again}
            </Button>
            <Button variant="primary" onPress={props.onDone} className="btn-wide">
              {strings.next}
            </Button>
          </div>
        </>
      )}
    </div>
  );
}
