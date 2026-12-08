import type { ReactNode } from 'react'

export function DistributionBar({
  parts,
  className = 'h-2',
}: {
  parts: { key: string; n: number; color: string }[]
  className?: string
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
  )
}

export function Dot({ color, className = 'size-2' }: { color: string; className?: string }) {
  return <i aria-hidden="true" className={`inline-block shrink-0 rounded-full ${className}`} style={{ background: color }} />
}

export function Chip({ children, tone = 'neutral' }: { children: ReactNode; tone?: 'neutral' | 'pending' | 'ink' }) {
  const tones = {
    neutral: 'bg-line-2 text-ink-2 ring-line',
    pending: 'bg-pending-soft text-pending ring-pending/20',
    ink: 'bg-ink text-white ring-ink',
  }
  return (
    <span
      className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ring-1 ring-inset ${tones[tone]}`}
    >
      {children}
    </span>
  )
}

export function Avatar({ name, className = 'size-8 text-xs' }: { name: string; className?: string }) {
  const n = Number(name.replace(/\D/g, '')) || 0
  const hues = ['#dfe8fb', '#d9efec', '#e6e3fa', '#d8e9f7', '#e3ecf3', '#dde3f5']
  return (
    <span
      aria-hidden="true"
      className={`inline-grid shrink-0 place-items-center rounded-full font-semibold text-ink-2 ${className}`}
      style={{ background: hues[n % hues.length] }}
    >
      {name.replace(/\D/g, '')}
    </span>
  )
}
