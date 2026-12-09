import { useEffect, useRef, type ReactNode } from 'react';
import { RawButton, RawDialog } from '@/components/ui/primitives';
import { IconAlertTriangle, IconInfo } from '@/design/icons';

export interface ConfirmAction {
  label: string;
  variant?: 'primary' | 'danger' | 'ghost';
  onClick: () => void;
}

export interface ConfirmConfig {
  title: string;
  body: ReactNode;
  tone?: 'danger' | 'info';
  actions: ConfirmAction[];
}

export default function ConfirmDialog({ config, onClose }: { config: ConfirmConfig | null; onClose: () => void }) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (config && !d.open) d.showModal();
    else if (!config && d.open) d.close();
  }, [config]);

  const danger = config?.tone === 'danger';
  const styles = {
    primary: 'bg-primary text-primary-foreground hover:brightness-110',
    danger: 'bg-wrong text-white hover:brightness-110',
    ghost: 'text-ink-2 hover:bg-line-2',
  };

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="confirm-title"
      className="m-auto w-[min(480px,calc(100vw-32px))] rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop"
    >
      {config && (
        <div className="p-7">
          <span
            className={`grid size-11 place-items-center rounded-full ${danger ? 'bg-wrong-soft text-wrong' : 'bg-primary-soft text-primary'}`}
          >
            {danger ? <IconAlertTriangle className="size-5" /> : <IconInfo className="size-5" />}
          </span>
          <h2 id="confirm-title" className="mt-5 text-lg font-semibold">
            {config.title}
          </h2>
          <div className="mt-2 text-[15px] leading-7 text-ink-2">{config.body}</div>
          <div className="mt-7 flex flex-wrap justify-end gap-2">
            {config.actions.map((a, i) => (
              <RawButton
                key={a.label}
                type="button"
                autoFocus={i === config.actions.length - 1}
                onClick={a.onClick}
                className={`rounded-full px-5 py-2.5 text-sm font-semibold transition ${styles[a.variant ?? 'ghost']}`}
              >
                {a.label}
              </RawButton>
            ))}
          </div>
        </div>
      )}
    </RawDialog>
  );
}
