// 置顶小工具条：平时盖在希沃白板上（ADR-8、D 的 US-2）。截屏题一键截下面那一页并展开出题。
import { Button } from '@heroui/react';
import { board, run, toast, useBoardView } from '../api';
import { formatSeconds, useNow } from '../design/clock';
import { ToastHost } from '../design/components';
import { strings } from '../strings';

export function ToolbarApp() {
  const view = useBoardView();
  const now = useNow(500);
  const lesson = view?.lesson ?? null;
  const live = lesson !== null && !lesson.ended;
  const open = lesson?.items.filter((item) => item.status === 'open') ?? [];
  const submitted = open.reduce((sum, item) => sum + item.submitted, 0);
  const endsAt = lesson?.timer?.endsAt ?? null;
  return (
    <div className="toolbar row">
      <span className="toolbar-drag" aria-hidden="true" />
      {live && open.length > 0 ? (
        <>
          <span className="toolbar-status">
            {strings.submittedCount(submitted, (lesson?.counts.joined ?? 0) * open.length)}
          </span>
          <Button
            variant="primary"
            onPress={() => void run({ c: 'items.close' }).then(() => run({ c: 'window.mode', mode: 'full' }))}
          >
            {strings.collect}
          </Button>
        </>
      ) : (
        <>
          <Button
            variant="primary"
            isDisabled={!live}
            onPress={() => {
              void board.captureScreen().then((shot) => {
                if (shot === null) toast('没截到屏幕');
                return run({ c: 'window.mode', mode: 'full' });
              });
            }}
          >
            {strings.checkClass}
          </Button>
          <Button
            isDisabled={!live}
            onPress={() =>
              void run({ c: 'buzz.open', excludeWinners: false }).then(() => run({ c: 'window.mode', mode: 'full' }))
            }
            variant="tertiary"
          >
            {strings.buzz}
          </Button>
          <Button
            isDisabled={!live}
            onPress={() =>
              void run({ c: 'pick', fromHands: false }).then(() => run({ c: 'window.mode', mode: 'full' }))
            }
            variant="tertiary"
          >
            {strings.pick}
          </Button>
        </>
      )}
      {endsAt !== null && now < endsAt + 3000 && <span className="toolbar-status">{formatSeconds(endsAt - now)}</span>}
      <span className="grow" />
      <Button onPress={() => void run({ c: 'window.mode', mode: 'full' })} variant="tertiary">
        {strings.expand}
      </Button>
      <ToastHost />
    </div>
  );
}
