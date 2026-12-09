import { useEffect, useRef, useState } from 'react';
import { RawButton, RawDialog } from '@/components/ui/primitives';
import { IconClose, IconMinusMedium, IconPlusMedium, IconUsers } from '@/design/icons';
import { Avatar } from './ui';

export interface ScoreTarget {
  type: 'student' | 'group';
  name: string;
}

const reasons = {
  add: ['积极发言', '答题优秀', '进步明显', '认真作答', '乐于助人'],
  sub: ['课堂走神', '未按时提交', '作答敷衍', '扰乱纪律'],
};

interface Props {
  target: ScoreTarget | null;
  current: number;
  onClose: () => void;
  onConfirm: (delta: number, reason: string | null) => void;
}

export default function ScoreDialog({ target, current, onClose, onConfirm }: Props) {
  const ref = useRef<HTMLDialogElement>(null);
  const [draft, setDraft] = useState<{
    target: ScoreTarget | null;
    kind: 'add' | 'sub';
    value: number | null;
    reason: string | null;
  }>({ target: null, kind: 'add', value: null, reason: null });

  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (target) {
      if (!d.open) d.showModal();
    } else if (d.open) d.close();
  }, [target]);

  const active = draft.target === target ? draft : { target, kind: 'add' as const, value: null, reason: null };
  const { kind, value, reason } = active;
  const setValue = (next: number | null) => setDraft({ ...active, target, value: next });
  const setReason = (next: string | null) => setDraft({ ...active, target, reason: next });

  const add = kind === 'add';
  const delta = value === null ? 0 : add ? value : -value;
  const tone = add ? 'var(--color-primary)' : 'var(--color-wrong)';

  const switchKind = (k: 'add' | 'sub') => {
    setDraft({ ...active, target, kind: k, reason: null });
  };

  const onKeyDown = (e: React.KeyboardEvent) => {
    if (e.target instanceof HTMLElement && e.target.closest('[data-score-reasons]')) return;
    if (/^[0-9]$/.test(e.key)) setValue(e.key === '0' ? 10 : Number(e.key));
    else if (e.key === '+' || e.key === '=') switchKind('add');
    else if (e.key === '-') switchKind('sub');
    else if (e.key === 'Enter' && value !== null) {
      e.preventDefault();
      onConfirm(delta, reason);
    }
  };

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onKeyDown={onKeyDown}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="score-title"
      className="m-auto w-[min(520px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop"
    >
      {target && (
        <div className="p-6 md:p-8">
          <div className="flex items-start justify-between gap-4">
            <div className="flex items-center gap-3.5">
              {target.type === 'student' ? (
                <Avatar name={target.name} className="size-12 text-sm" />
              ) : (
                <span className="grid size-12 place-items-center rounded-full bg-primary-soft text-primary">
                  <IconUsers className="size-5" />
                </span>
              )}
              <div>
                <div className="text-xs text-muted-foreground">
                  {target.type === 'student' ? '为学生评分' : '为小组评分'}
                </div>
                <h2 id="score-title" className="mt-0.5 font-serif text-[22px] font-semibold">
                  {target.name}
                </h2>
              </div>
            </div>
            <form method="dialog">
              <RawButton
                type="submit"
                aria-label="关闭评分"
                className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
              >
                <IconClose className="size-4" />
              </RawButton>
            </form>
          </div>

          <div
            role="radiogroup"
            aria-label="评分类型"
            className="relative mt-7 grid grid-cols-2 rounded-full bg-line-2 p-1 ring-1 ring-line ring-inset"
          >
            <span
              aria-hidden="true"
              className="absolute inset-y-1 left-1 w-[calc(50%-4px)] rounded-full shadow-md transition-all duration-300"
              style={{ transform: add ? 'translateX(0)' : 'translateX(100%)', background: tone }}
            />
            {(['add', 'sub'] as const).map((k) => (
              <RawButton
                key={k}
                type="button"
                role="radio"
                aria-checked={kind === k}
                onClick={() => switchKind(k)}
                className={`relative z-10 flex items-center justify-center gap-1.5 rounded-full py-2.5 text-[15px] font-semibold transition-colors ${
                  kind === k ? 'text-white' : 'text-muted-foreground hover:text-ink'
                }`}
              >
                {k === 'add' ? <IconPlusMedium className="size-4" /> : <IconMinusMedium className="size-4" />}
                {k === 'add' ? '加分' : '减分'}
              </RawButton>
            ))}
          </div>

          <div role="radiogroup" aria-label="分值" className="mt-6 grid grid-cols-5 gap-2.5">
            {Array.from({ length: 10 }, (_, i) => i + 1).map((n) => {
              const sel = value === n;
              return (
                <RawButton
                  key={n}
                  type="button"
                  role="radio"
                  aria-checked={sel}
                  autoFocus={n === 1}
                  onClick={() => setValue(n)}
                  className={`aspect-[1.15] rounded-2xl border text-[22px] font-semibold tabular-nums transition ${
                    sel
                      ? 'scale-[1.04] text-white shadow-pop'
                      : 'border-line text-ink-2 hover:border-faint hover:bg-paper'
                  }`}
                  style={sel ? { background: tone, borderColor: tone } : undefined}
                >
                  {add ? '+' : '−'}
                  {n}
                </RawButton>
              );
            })}
          </div>

          <div className="mt-6">
            <div className="text-xs font-medium text-muted-foreground">理由（可选）</div>
            <div data-score-reasons className="mt-2.5 flex flex-wrap gap-2">
              {reasons[kind].map((r) => {
                const sel = reason === r;
                return (
                  <RawButton
                    key={r}
                    type="button"
                    aria-pressed={sel}
                    onClick={() => setReason(sel ? null : r)}
                    className={`rounded-full border px-3.5 py-1.5 text-sm transition ${
                      sel ? 'border-transparent text-white' : 'border-line text-ink-2 hover:border-faint'
                    }`}
                    style={sel ? { background: tone } : undefined}
                  >
                    {r}
                  </RawButton>
                );
              })}
            </div>
          </div>

          <div className="mt-8 flex items-center justify-between gap-4 border-t border-line-2 pt-5">
            <div className="text-sm text-muted-foreground">
              当前积分 <b className="font-semibold text-ink tabular-nums">{current}</b>
              {value !== null && (
                <>
                  <span className="mx-1.5 text-faint">→</span>
                  <b className="font-semibold tabular-nums" style={{ color: tone }}>
                    {current + delta}
                  </b>
                </>
              )}
            </div>
            <div className="flex gap-2">
              <RawButton
                type="button"
                onClick={() => ref.current?.close()}
                className="rounded-full px-5 py-2.5 text-sm font-medium text-ink-2 transition hover:bg-line-2"
              >
                取消
              </RawButton>
              <RawButton
                type="button"
                disabled={value === null}
                onClick={() => onConfirm(delta, reason)}
                className="rounded-full px-6 py-2.5 text-sm font-semibold text-white transition hover:brightness-110 disabled:cursor-not-allowed disabled:opacity-35"
                style={{ background: value === null ? 'var(--color-hero)' : tone }}
              >
                确认
              </RawButton>
            </div>
          </div>
        </div>
      )}
    </RawDialog>
  );
}
