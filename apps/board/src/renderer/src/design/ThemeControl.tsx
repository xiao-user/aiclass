import { Field, FieldLabel } from '@/components/ui/field';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { useTheme } from './useTheme';
import { parseTheme } from './theme-store';

export function ThemeControl({ inline = false }: { readonly inline?: boolean }) {
  const { mode, setTheme } = useTheme();
  const group = (
    <ToggleGroup
      type="single"
      value={mode}
      onValueChange={(value) => {
        if (value) setTheme(parseTheme(value));
      }}
      aria-labelledby="appearance-label"
      variant="outline"
    >
      <ToggleGroupItem value="system">跟随系统</ToggleGroupItem>
      <ToggleGroupItem value="light">浅色</ToggleGroupItem>
      <ToggleGroupItem value="dark">深色</ToggleGroupItem>
    </ToggleGroup>
  );
  if (inline) {
    return (
      <div className="flex items-center justify-between gap-3 px-3.5 py-2.5">
        <span id="appearance-label" className="text-sm font-medium text-foreground">
          外观
        </span>
        {group}
      </div>
    );
  }
  return (
    <Field>
      <FieldLabel id="appearance-label">外观</FieldLabel>
      {group}
    </Field>
  );
}
