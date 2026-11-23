import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconPause, IconPlay, IconSettingsSliderHor, IconStop } from '@/design/icons';
import { useRef, useState } from 'react';
import type { BoardView } from '../../../../shared/board-view';
import type { BoardCommand } from '../../../../shared/commands';
import { run, useBoardView } from '../../api';
import { useNow } from '../../design/clock';
import { WindowControls } from '../../design/WindowControls';
import './timer.css';

const DURATIONS = [30, 60, 120, 180, 300, 600];
const MAX_DURATION = 3600;
const DURATION_KEY = 'aiclass.timer.duration.v1';

function validDuration(value: number): boolean {
  return Number.isInteger(value) && value > 0 && value <= MAX_DURATION;
}

function savedDuration(): number {
  try {
    const value = Number(localStorage.getItem(DURATION_KEY));
    return validDuration(value) ? value : 60;
  } catch {
    return 60;
  }
}

function timerDigits(ms: number): string {
  const seconds = Math.ceil(Math.max(0, ms) / 1000);
  return `${String(Math.floor(seconds / 60)).padStart(2, '0')}:${String(seconds % 60).padStart(2, '0')}`;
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
  const now = useNow({ snapshotTime: view.now });
  const timer = view.timer;
  const endsAt = timer?.endsAt ?? null;
  const running = endsAt !== null && endsAt > now;
  const paused = timer?.pausedMs !== undefined;
  const active = running || paused;
  const finished = !active && endsAt !== null && !preview;
  const state = running ? 'running' : paused ? 'paused' : finished ? 'finished' : 'ready';
  const remaining = timer?.pausedMs ?? (running ? endsAt - now : finished ? 0 : seconds * 1000);
  const duration = active ? (timer?.durationMs ?? remaining) : seconds * 1000;
  const elapsed = Math.max(0, duration - remaining);
  const progress = duration > 0 ? Math.min(1, elapsed / duration) : 0;
  const status = running ? '计时中' : paused ? '已暂停' : finished ? '时间到' : '准备';

  const selectDuration = (value: number) => {
    setSeconds(value);
    setPreview(true);
    try {
      localStorage.setItem(DURATION_KEY, String(value));
    } catch {
      return;
    }
  };
  const perform = async (command: BoardCommand) => {
    if (pending.current) return;
    pending.current = true;
    setBusy(true);
    try {
      if (await run(command)) setPreview(false);
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };

  return (
    <div className="app timer-window" data-timer-state={state}>
      <header className="topbar">
        <h1 className="topbar-title grow">计时</h1>
        <span className="timer-status" role="status">
          <i aria-hidden="true" />
          {status}
        </span>
      </header>
      <main className="timer-window-content">
        <div className="timer-display">
          <div className="timer-dial">
            <svg className="timer-dial-ring" viewBox="0 0 100 100" aria-hidden="true">
              <circle className="timer-dial-track" cx="50" cy="50" r="45" pathLength="100" />
              <circle
                className="timer-dial-value"
                cx="50"
                cy="50"
                r="45"
                pathLength="100"
                strokeDasharray="100"
                strokeDashoffset={100 - progress * 100}
              />
            </svg>
            <div className="timer-dial-center">
              <span>剩余时间</span>
              <div className="timer-digits" role="timer" aria-label="剩余时间">
                {timerDigits(remaining)}
              </div>
            </div>
          </div>
          <div className="timer-elapsed" aria-label="计时进度">
            <span>已用 {timerDigits(elapsed)}</span>
            <span>总计 {timerDigits(duration)}</span>
          </div>
        </div>
        <div className="timer-duration" inert={active}>
          <div className="timer-duration-inner">
            <div className="timer-duration-heading">
              <strong>计时时长</strong>
              <span>{DURATIONS.includes(seconds) ? `${seconds / 60} 分钟` : timerDigits(seconds * 1000)}</span>
            </div>
            <div className="timer-setup">
              <ToggleGroup
                type="single"
                value={String(seconds)}
                aria-label="计时时长"
                onValueChange={(value) => selectDuration(value ? Number(value) : seconds)}
              >
                {DURATIONS.map((value) => (
                  <ToggleGroupItem key={value} value={String(value)}>
                    {value >= 60 ? `${value / 60} 分钟` : `${value} 秒`}
                  </ToggleGroupItem>
                ))}
              </ToggleGroup>
              <CustomDuration seconds={seconds} onSelect={selectDuration} active={active} />
            </div>
          </div>
        </div>
      </main>
      <footer className="bottom-dock window-footer">
        <div className="timer-actions">
          <Button
            size="lg"
            onClick={() =>
              void perform(
                running
                  ? { c: 'timer.pause' }
                  : paused
                    ? { c: 'timer.resume' }
                    : { c: 'timer.set', seconds, label: null },
              )
            }
            disabled={busy}
          >
            {running ? <IconPause aria-hidden="true" /> : <IconPlay aria-hidden="true" />}
            {running ? '暂停计时' : paused ? '继续计时' : '开始计时'}
          </Button>
          {active && (
            <Button
              size="lg"
              variant="secondary"
              onClick={() => void perform({ c: 'timer.set', seconds: null, label: null })}
              disabled={busy}
            >
              <IconStop aria-hidden="true" />
              结束计时
            </Button>
          )}
        </div>
        <WindowControls view={view} />
      </footer>
    </div>
  );
}

function CustomDuration({
  seconds,
  onSelect,
  active,
}: {
  readonly seconds: number;
  readonly onSelect: (value: number) => void;
  readonly active: boolean;
}) {
  const [open, setOpen] = useState(false);
  if (active && open) setOpen(false);

  return (
    <Popover open={open && !active} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <Button variant="secondary" aria-pressed={!DURATIONS.includes(seconds)}>
          <IconSettingsSliderHor aria-hidden="true" />
          自定义
        </Button>
      </PopoverTrigger>
      <PopoverContent aria-label="自定义时长" className="timer-custom" side="top" collisionPadding={8}>
        <form
          onSubmit={(event) => {
            event.preventDefault();
            const fields = new FormData(event.currentTarget);
            const value = Number(fields.get('minutes')) * 60 + Number(fields.get('seconds'));
            if (!validDuration(value)) {
              const field = event.currentTarget.elements.namedItem('minutes') as HTMLInputElement;
              field.setCustomValidity('请输入 1 秒到 60 分钟的时长');
              field.reportValidity();
              return;
            }
            onSelect(value);
            setOpen(false);
          }}
          onInput={(event) => {
            const field = event.currentTarget.elements.namedItem('minutes') as HTMLInputElement;
            field.setCustomValidity('');
          }}
        >
          <div className="timer-custom-fields">
            <label>
              分钟
              <Input type="number" name="minutes" min={0} max={60} defaultValue={Math.floor(seconds / 60)} />
            </label>
            <label>
              秒
              <Input type="number" name="seconds" min={0} max={59} defaultValue={seconds % 60} />
            </label>
          </div>
          <Button type="submit">设定时长</Button>
        </form>
      </PopoverContent>
    </Popover>
  );
}
