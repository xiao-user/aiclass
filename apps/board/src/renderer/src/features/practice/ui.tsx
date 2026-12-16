import { useEffect, useState, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { IconSparkles } from '@/design/icons';

export function DistributionBar({
  parts,
  className = 'h-2',
}: {
  parts: { key: string; n: number; color: string }[];
  className?: string;
}) {
  return (
    <div className={`flex w-full gap-[3px] overflow-hidden rounded-full ${className}`} aria-hidden="true">
      {parts
        .filter((p) => p.n > 0)
        .map((p) => (
          <i
            key={p.key}
            className="block h-full rounded-full transition-[flex-grow] duration-500"
            style={{ flexGrow: p.n, background: p.color }}
          />
        ))}
    </div>
  );
}

export function Dot({ color, className = 'size-2' }: { color: string; className?: string }) {
  return (
    <i aria-hidden="true" className={`inline-block shrink-0 rounded-full ${className}`} style={{ background: color }} />
  );
}

export function Chip({ children, tone = 'neutral' }: { children: ReactNode; tone?: 'neutral' | 'pending' | 'ink' }) {
  const tones = {
    neutral: 'bg-muted text-muted-foreground ring-border',
    pending: 'bg-violet-3 text-violet-11 ring-violet-11/20',
    ink: 'bg-hero text-white ring-hero',
  };
  return (
    <span
      className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ring-1 ring-inset ${tones[tone]}`}
    >
      {children}
    </span>
  );
}

const AVATAR_VARS = [
  'var(--brand-3)',
  'var(--green-3)',
  'var(--violet-3)',
  'var(--brand-4)',
  'var(--slate-4)',
  'var(--violet-4)',
];

export function Avatar({ name, className = 'size-8 text-xs' }: { name: string; className?: string }) {
  const digits = name.replace(/\D/g, '');
  const n = digits ? Number(digits) : Array.from(name).reduce((sum, ch) => sum + ch.charCodeAt(0), 0);
  const label = digits || name.slice(-2);
  return (
    <span
      aria-hidden="true"
      className={`inline-grid shrink-0 place-items-center rounded-full font-semibold text-muted-foreground ${className}`}
      style={{ background: AVATAR_VARS[n % AVATAR_VARS.length] }}
    >
      {label}
    </span>
  );
}

export function AiChip({
  state,
  done,
  total,
  idle,
}: {
  state: 'none' | 'grading' | 'done';
  done: number;
  total: number;
  idle?: boolean;
}) {
  if (state === 'none' && !idle) return null;
  const grading = state === 'grading';
  return (
    <span
      className={`flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ${
        grading ? 'bg-violet-3 text-violet-11' : 'bg-muted text-muted-foreground'
      }`}
    >
      <IconSparkles className={`size-3 ${grading ? 'animate-pulse' : 'text-violet-11'}`} />
      {idle ? 'AI 批改' : grading ? `AI 批改中${total ? ` ${done}/${total}` : ''}` : 'AI 已批改'}
    </span>
  );
}

const EMPTY_SELECT_VALUE = '__empty__';

export function ActionButton({
  children,
  icon,
  onClick,
  variant,
  disabled,
}: {
  children: ReactNode;
  icon?: ReactNode;
  onClick: () => void;
  variant: 'accent' | 'ink' | 'outline' | 'ghost' | 'danger';
  disabled?: boolean;
}) {
  const mapped =
    variant === 'accent' ? 'default' : variant === 'ink' ? 'secondary' : variant === 'danger' ? 'destructive' : variant;
  return (
    <Button type="button" size="lg" variant={mapped} onClick={onClick} disabled={disabled}>
      {icon}
      {children}
    </Button>
  );
}

export function FilterSelect({
  label,
  value,
  options,
  onChange,
}: {
  label: string;
  value: string;
  options: { value: string; label: string }[];
  onChange: (v: string) => void;
}) {
  const safeValue = value === '' ? EMPTY_SELECT_VALUE : value;
  return (
    <Select value={safeValue} onValueChange={(next) => onChange(next === EMPTY_SELECT_VALUE ? '' : next)}>
      <SelectTrigger size="lg" aria-label={label}>
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        {options.map((o) => (
          <SelectItem key={o.value || EMPTY_SELECT_VALUE} value={o.value === '' ? EMPTY_SELECT_VALUE : o.value}>
            {o.label}
          </SelectItem>
        ))}
      </SelectContent>
    </Select>
  );
}

export function coverForSubject(subject?: string): { glyph: string; bgClass: string } {
  if (subject === '数学') return { glyph: '数', bgClass: 'cover-math' };
  if (subject === '英语') return { glyph: 'En', bgClass: 'cover-en' };
  if (subject === '语文') return { glyph: '文', bgClass: 'cover-zh' };
  if (subject === '物理') return { glyph: '物', bgClass: 'cover-math' };
  if (subject === '化学') return { glyph: '化', bgClass: 'cover-en' };
  const ch = subject?.trim().slice(0, 1);
  return { glyph: ch || '练', bgClass: 'cover-zh' };
}

export function useElapsed(startedAt: number): number {
  const [now, setNow] = useState(() => Date.now());
  useEffect(() => {
    const id = window.setInterval(() => setNow(Date.now()), 1000);
    return () => window.clearInterval(id);
  }, []);
  return Math.max(0, Math.floor((now - startedAt) / 1000));
}
