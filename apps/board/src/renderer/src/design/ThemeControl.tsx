import { Field, FieldLabel } from '@/components/ui/field';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { useTheme } from './useTheme';
import { parseTheme } from './theme-store';

export function ThemeControl() {
  const { mode, setTheme } = useTheme();
  return (
    <Field>
      <FieldLabel id="appearance-label">外观</FieldLabel>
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
    </Field>
  );
}
