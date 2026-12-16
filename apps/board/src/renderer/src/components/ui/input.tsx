import * as React from 'react';
import { cn } from 'cn';

type InputProps = React.ComponentProps<'input'> & {
  controlSize?: 'default' | 'lg';
  variant?: 'default' | 'filled';
};

function Input({ className, type, controlSize, variant, ...props }: InputProps) {
  return (
    <input
      type={type}
      data-slot="input"
      className={cn(
        'h-8 w-full min-w-0 rounded-lg border border-input bg-transparent px-2.5 py-1 text-base transition-colors outline-hidden file:inline-flex file:h-6 file:border-0 file:bg-transparent file:text-sm file:font-medium file:text-foreground placeholder:text-muted-foreground field-focus disabled:pointer-events-none disabled:cursor-not-allowed disabled:bg-input/50 disabled:opacity-50 aria-invalid:border-destructive md:text-sm dark:bg-input/30 dark:disabled:bg-input/80 dark:aria-invalid:border-destructive/50',
        controlSize === 'lg' && 'h-9',
        variant === 'filled' && 'bg-card dark:bg-card',
        className,
      )}
      {...props}
    />
  );
}

export { Input };
