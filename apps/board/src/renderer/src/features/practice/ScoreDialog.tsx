import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { RawButton } from '@/components/ui/primitives';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconMinusMedium, IconPlusMedium, IconUsers } from '@/design/icons';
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
  const [draft, setDraft] = useState<{
    target: ScoreTarget | null;
    kind: 'add' | 'sub';
    value: number | null;
    reason: string | null;
  }>({ target: null, kind: 'add', value: null, reason: null });

  const active = draft.target === target ? draft : { target, kind: 'add' as const, value: null, reason: null };
  const { kind, value, reason } = active;
  const setValue = (next: number | null) => setDraft({ ...active, target, value: next });
  const setReason = (next: string | null) => setDraft({ ...active, target, reason: next });

  const add = kind === 'add';
  const delta = value === null ? 0 : add ? value : -value;
  const tone = add ? 'var(--brand-9)' : 'var(--red-11)';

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
    <Dialog open={target !== null} onOpenChange={(open) => !open && onClose()}>
      <DialogContent aria-describedby={undefined} onKeyDown={onKeyDown} className="sm:max-w-[500px]">
        {target && (
          <>
            <DialogHeader>
              <div className="flex items-center gap-3.5">
                {target.type === 'student' ? (
                  <Avatar name={target.name} className="size-11 text-sm" />
                ) : (
                  <span className="grid size-11 place-items-center rounded-lg bg-brand-3 text-primary">
                    <IconUsers className="size-5" />
                  </span>
                )}
                <div>
                  <div className="text-xs text-muted-foreground">
                    {target.type === 'student' ? '为学生评分' : '为小组评分'}
                  </div>
                  <DialogTitle className="mt-0.5 text-lg">{target.name}</DialogTitle>
                </div>
              </div>
            </DialogHeader>

            <ToggleGroup
              type="single"
              variant="outline"
              size="lg"
              aria-label="评分类型"
              value={kind}
              onValueChange={(next) => {
                if (next === 'add' || next === 'sub') switchKind(next);
              }}
              className="grid w-full grid-cols-2"
            >
              <ToggleGroupItem value="add" className="w-full">
                <IconPlusMedium className="size-4" />
                加分
              </ToggleGroupItem>
              <ToggleGroupItem value="sub" className="w-full">
                <IconMinusMedium className="size-4" />
                减分
              </ToggleGroupItem>
            </ToggleGroup>

            <div role="radiogroup" aria-label="分值" className="grid grid-cols-5 gap-2">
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
                    className={`aspect-[1.15] rounded-lg border text-xl font-semibold tabular-nums transition ${
                      sel
                        ? 'text-white shadow-sm'
                        : 'border-border bg-card text-muted-foreground hover:border-slate-10 hover:bg-slate-2'
                    }`}
                    style={sel ? { background: tone, borderColor: tone } : undefined}
                  >
                    {add ? '+' : '−'}
                    {n}
                  </RawButton>
                );
              })}
            </div>

            <div>
              <div className="text-xs font-medium text-muted-foreground">理由（可选）</div>
              <div data-score-reasons className="mt-2 flex flex-wrap gap-2">
                {reasons[kind].map((r) => {
                  const sel = reason === r;
                  return (
                    <Button
                      key={r}
                      type="button"
                      variant={sel ? (add ? 'default' : 'destructive') : 'outline'}
                      aria-pressed={sel}
                      onClick={() => setReason(sel ? null : r)}
                    >
                      {r}
                    </Button>
                  );
                })}
              </div>
            </div>

            <DialogFooter className="items-center sm:justify-between">
              <div className="text-sm text-muted-foreground">
                当前积分 <b className="font-semibold text-foreground tabular-nums">{current}</b>
                {value !== null && (
                  <>
                    <span className="mx-1.5 text-slate-10">→</span>
                    <b className="font-semibold tabular-nums" style={{ color: tone }}>
                      {current + delta}
                    </b>
                  </>
                )}
              </div>
              <div className="flex gap-2">
                <Button type="button" size="lg" variant="secondary" onClick={onClose}>
                  取消
                </Button>
                <Button
                  type="button"
                  size="lg"
                  variant={add ? 'default' : 'destructive'}
                  disabled={value === null}
                  onClick={() => onConfirm(delta, reason)}
                >
                  确认
                </Button>
              </div>
            </DialogFooter>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
