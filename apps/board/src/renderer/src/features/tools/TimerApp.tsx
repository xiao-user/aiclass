import { Button } from '@/components/ui/button';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';

import { useRef, useState } from 'react';
import type { BoardView } from '../../../../shared/board-view';
import { run, useBoardView } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { WindowControls } from '../../design/WindowControls';

const DURATIONS = ['30', '60', '120', '180', '300', '600'];
const DURATION_KEY = 'aiclass.timer.duration.v1';
function savedDuration(): string {
  try {
    const value = localStorage.getItem(DURATION_KEY);
    return value !== null && DURATIONS.includes(value) ? value : '60';
  } catch {
    return '60';
  }
}

export function TimerApp() {
  const view = useBoardView();
  if (view === null) return null;
  return <TimerWindow view={view} />;
}
function TimerWindow({ view }: { readonly view: BoardView }) {
  const [seconds, setSeconds] = useState(savedDuration);
  const [preview, setPreview] = useState(false);
  const [busy, setBusy] = useState(false);
  const pending = useRef(false);
  const now = useNow(250);
  const endsAt = view.timer?.endsAt ?? null;
  const running = endsAt !== null && endsAt > now;
  const setTimer = async (value: number | null) => {
    if (pending.current) return;
    pending.current = true;
    setBusy(true);
    try {
      if (await run({ c: 'timer.set', seconds: value, label: null })) setPreview(false);
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  return (
    <div className="app timer-window" data-running={running || undefined}>
      <header className="topbar">
        <h1 className="topbar-title">计时</h1>
      </header>
      <main className="timer-window-content col">
        <span className="section-label">
          {running ? '专注时间' : endsAt !== null && !preview ? '计时结束' : '准备开始'}
        </span>
        <div
          className={`timer-digits${endsAt !== null && !running && !preview ? ' timer-done' : ''}`}
          role="timer"
          aria-label="剩余时间"
        >
          {formatSeconds(endsAt === null || (!running && preview) ? Number(seconds) * 1000 : endsAt - now)}
        </div>
        {!running && (
          <ToggleGroup
            type="single"
            variant="outline"
            className="wrap"
            aria-label="计时时长"
            value={seconds}
            onValueChange={(value) => {
              const selected = value || seconds;
              setSeconds(selected);
              setPreview(true);
              try {
                localStorage.setItem(DURATION_KEY, selected);
              } catch {
                // The duration stays selected until this window closes.
              }
            }}
          >
            {DURATIONS.map((value) => (
              <ToggleGroupItem key={value} value={value}>
                {Number(value) >= 60 ? `${Number(value) / 60} 分钟` : `${value} 秒`}
              </ToggleGroupItem>
            ))}
          </ToggleGroup>
        )}
        <Button onClick={() => void setTimer(running ? null : Number(seconds))} disabled={busy}>
          {running ? '结束计时' : '开始计时'}
        </Button>
      </main>
      <footer className="bottom-dock window-footer">
        <WindowControls view={view} />
      </footer>
    </div>
  );
}
