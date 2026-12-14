import type { ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle,
} from '@/components/ui/dialog';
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
  const danger = config?.tone === 'danger';

  return (
    <Dialog open={config !== null} onOpenChange={(open) => !open && onClose()}>
      <DialogContent showCloseButton={false} className="sm:max-w-[440px]">
        {config && (
          <>
            <DialogHeader>
              <div className="flex items-center gap-3">
                <span
                  className={`grid size-9 shrink-0 place-items-center rounded-lg ${danger ? 'bg-wrong-soft text-wrong' : 'bg-primary-soft text-primary'}`}
                >
                  {danger ? <IconAlertTriangle className="size-4" /> : <IconInfo className="size-4" />}
                </span>
                <DialogTitle>{config.title}</DialogTitle>
              </div>
              <DialogDescription asChild>
                <div className="pt-1 leading-6 text-muted-foreground">{config.body}</div>
              </DialogDescription>
            </DialogHeader>
            <DialogFooter>
              {config.actions.map((a, i) => (
                <Button
                  key={a.label}
                  type="button"
                  size="lg"
                  autoFocus={i === config.actions.length - 1}
                  variant={a.variant === 'primary' ? 'default' : a.variant === 'danger' ? 'destructive' : 'secondary'}
                  onClick={a.onClick}
                >
                  {a.label}
                </Button>
              ))}
            </DialogFooter>
          </>
        )}
      </DialogContent>
    </Dialog>
  );
}
