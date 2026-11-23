import { useEffect, useState, type ReactNode, type Ref } from 'react';
import { toast as showToast } from 'sonner';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from '@/components/ui/dialog';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { Toaster } from '@/components/ui/sonner';
import { onToast } from '../api';
import { strings } from '../strings';

interface Option<T extends string> {
  readonly value: T;
  readonly label: string;
}

export function Segmented<T extends string>(props: {
  readonly value: T | '';
  readonly options: readonly Option<T>[];
  readonly onChange: (value: T) => void;
  readonly label: string;
  readonly wrap?: boolean;
  readonly size?: 'default' | 'lg';
}) {
  return (
    <ToggleGroup
      type="single"
      variant="outline"
      size={props.size}
      aria-label={props.label}
      value={props.value}
      className={props.wrap ? 'wrap' : ''}
      onValueChange={(value) => {
        if (value) props.onChange(value as T);
      }}
    >
      {props.options.map((option) => (
        <ToggleGroupItem key={option.value} value={option.value}>
          {option.label}
        </ToggleGroupItem>
      ))}
    </ToggleGroup>
  );
}
export function MultiSegmented(props: {
  readonly value: readonly string[];
  readonly options: readonly (Option<string> & { readonly disabled?: boolean })[];
  readonly onChange: (value: readonly string[]) => void;
  readonly label: string;
}) {
  return (
    <ToggleGroup
      type="multiple"
      variant="outline"
      aria-label={props.label}
      value={[...props.value]}
      className="wrap"
      onValueChange={props.onChange}
    >
      {props.options.map((option) => (
        <ToggleGroupItem key={option.value} value={option.value} disabled={option.disabled}>
          {option.label}
        </ToggleGroupItem>
      ))}
    </ToggleGroup>
  );
}

export function Sheet({
  bodyRef,
  ...props
}: {
  readonly title: string;
  readonly children: ReactNode;
  readonly onClose: () => void;
  readonly footer?: ReactNode;
  readonly size?: 'md' | 'lg' | 'full';
  readonly className?: string;
  readonly windowed?: boolean;
  readonly bodyRef?: Ref<HTMLDivElement>;
}) {
  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open) props.onClose();
      }}
    >
      <DialogContent
        showCloseButton={false}
        aria-describedby={undefined}
        data-size={props.size ?? 'lg'}
        data-windowed={props.windowed || undefined}
        className={`app-dialog ${props.size === 'full' ? 'full-sheet' : 'touch-sheet'} ${props.className ?? ''}`}
      >
        <DialogHeader>
          <DialogTitle>{props.title}</DialogTitle>
        </DialogHeader>
        <div ref={bodyRef} className="sheet-body">
          {props.children}
        </div>
        <DialogFooter className="sheet-footer">
          {props.footer ?? (
            <Button variant="secondary" onClick={props.onClose}>
              {strings.close}
            </Button>
          )}
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}

export function HoldButton({
  children,
  onReveal,
  disabled = false,
  size = 'default',
}: {
  readonly children: ReactNode;
  readonly onReveal: (shown: boolean) => void;
  readonly disabled?: boolean;
  readonly size?: 'default' | 'lg';
}) {
  return (
    <Button
      variant="secondary"
      size={size}
      disabled={disabled}
      onPointerDown={(event) => {
        if (event.button !== 0) return;
        event.currentTarget.setPointerCapture(event.pointerId);
        onReveal(true);
      }}
      onPointerUp={() => onReveal(false)}
      onPointerCancel={() => onReveal(false)}
      onLostPointerCapture={() => onReveal(false)}
      onBlur={() => onReveal(false)}
      onKeyDown={(event) => {
        if (event.key === ' ' || event.key === 'Enter') {
          event.preventDefault();
          onReveal(true);
        }
      }}
      onKeyUp={(event) => {
        if (event.key === ' ' || event.key === 'Enter') onReveal(false);
      }}
    >
      {children}
    </Button>
  );
}
export function HoldToReveal(props: { readonly label: string; readonly children: ReactNode }) {
  const [shown, setShown] = useState(false);
  useEffect(() => {
    if (!shown) return;
    const hide = () => setShown(false);
    window.addEventListener('blur', hide);
    document.addEventListener('visibilitychange', hide);
    return () => {
      window.removeEventListener('blur', hide);
      document.removeEventListener('visibilitychange', hide);
    };
  }, [shown]);
  return (
    <div className="hold">
      <HoldButton onReveal={setShown}>{props.label}</HoldButton>
      {shown && <div className="hold-content">{props.children}</div>}
    </div>
  );
}
export function ToastHost() {
  useEffect(
    () =>
      onToast((message) => {
        showToast(message);
      }),
    [],
  );
  return <Toaster position="bottom-center" />;
}
