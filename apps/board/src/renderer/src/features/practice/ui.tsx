import { useEffect, useState, type ReactNode } from 'react';
import { RawButton, RawSelect } from '@/components/ui/primitives';
import { IconChevronDown, IconSparkles } from '@/design/icons';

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
    neutral: 'bg-line-2 text-ink-2 ring-line',
    pending: 'bg-pending-soft text-pending ring-pending/20',
    ink: 'bg-hero text-hero-fg ring-hero',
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
  'var(--avatar-0)',
  'var(--avatar-1)',
  'var(--avatar-2)',
  'var(--avatar-3)',
  'var(--avatar-4)',
  'var(--avatar-5)',
];

export function Avatar({ name, className = 'size-8 text-xs' }: { name: string; className?: string }) {
  const digits = name.replace(/\D/g, '');
  const n = digits ? Number(digits) : Array.from(name).reduce((sum, ch) => sum + ch.charCodeAt(0), 0);
  const label = digits || name.slice(-2);
  return (
    <span
      aria-hidden="true"
      className={`inline-grid shrink-0 place-items-center rounded-full font-semibold text-ink-2 ${className}`}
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
        grading ? 'bg-pending-soft text-pending' : 'bg-line-2 text-ink-2'
      }`}
    >
      <IconSparkles className={`size-3 ${grading ? 'animate-pulse' : 'text-pending'}`} />
      {idle ? 'AI 批改' : grading ? `AI 批改中${total ? ` ${done}/${total}` : ''}` : 'AI 已批改'}
    </span>
  );
}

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
  const styles = {
    accent: 'bg-primary text-primary-foreground shadow-accent hover:brightness-110',
    ink: 'bg-ink text-surface hover:opacity-90',
    outline: 'border border-line bg-surface text-ink-2 hover:border-faint hover:text-ink',
    ghost: 'text-ink-2 hover:bg-line-2 hover:text-ink',
    danger: 'text-wrong hover:bg-wrong-soft',
  };
  return (
    <RawButton
      type="button"
      onClick={onClick}
      disabled={disabled}
      className={`flex items-center gap-1.5 rounded-full py-2 pr-5 pl-4 text-sm font-medium whitespace-nowrap transition disabled:pointer-events-none disabled:opacity-40 ${styles[variant]}`}
    >
      {icon}
      {children}
    </RawButton>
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
  return (
    <label className="flex items-center gap-2 text-sm text-muted-foreground">
      <span className="hidden sm:inline">{label}</span>
      <span className="relative">
        <RawSelect
          value={value}
          onChange={(e) => onChange(e.target.value)}
          aria-label={label}
          className="appearance-none rounded-full border border-line bg-surface py-1.5 pr-9 pl-4 text-sm font-medium text-ink shadow-xs transition outline-none hover:border-faint focus-visible:ring-2 focus-visible:ring-primary/40"
        >
          {options.map((o) => (
            <option key={o.value} value={o.value}>
              {o.label}
            </option>
          ))}
        </RawSelect>
        <IconChevronDown className="pointer-events-none absolute top-1/2 right-3 size-4 -translate-y-1/2 text-muted-foreground" />
      </span>
    </label>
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
