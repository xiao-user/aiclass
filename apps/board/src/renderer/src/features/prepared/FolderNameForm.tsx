import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Field, FieldGroup } from '@/components/ui/field';
import { Popover, PopoverTrigger, PopoverContent, PopoverTitle } from '@/components/ui/popover';
import { IconPlusMedium } from '@/design/icons';

import { useState } from 'react';

export function FolderNameForm({
  initialName,
  create = false,
  busy,
  onSave,
}: {
  readonly initialName: string;
  readonly create?: boolean;
  readonly busy: boolean;
  readonly onSave: (name: string) => Promise<boolean>;
}) {
  const [open, setOpen] = useState(false);
  const [name, setName] = useState(initialName);
  const title = create ? '新建文件夹' : '重命名文件夹';
  return (
    <Popover
      onOpenChange={(next) => {
        if (busy) return;
        if (next) setName(initialName);
        setOpen(next);
      }}
      open={open}
    >
      <PopoverTrigger asChild>
        <Button variant="secondary" disabled={busy}>
          {create && <IconPlusMedium aria-hidden="true" />}
          {create ? '新建文件夹' : '重命名'}
        </Button>
      </PopoverTrigger>
      <PopoverContent
        className="prepared-name-popover dialog-surface"
        side="top"
        align={create ? 'start' : 'end'}
        sideOffset={8}
        collisionPadding={16}
        onEscapeKeyDown={(event) => {
          if (busy) event.preventDefault();
        }}
        aria-label={title}
      >
        <form
          className="prepared-name-form"
          onSubmit={(event) => {
            event.preventDefault();
            if (busy || !name.trim()) return;
            void onSave(name.trim()).then((ok) => {
              if (ok) setOpen(false);
            });
          }}
        >
          <PopoverTitle>{title}</PopoverTitle>
          <FieldGroup>
            <Field>
              <Input
                aria-label="文件夹名称"
                value={name}
                onChange={(event) => setName(event.target.value)}
                maxLength={80}
                autoFocus
                autoComplete="off"
                onFocus={(event) => event.currentTarget.select()}
                placeholder="例如：今天的数学课"
                disabled={busy}
                required
                id="input-foldernameform-1"
              />
            </Field>
          </FieldGroup>
          <div className="dialog-actions">
            <Button type="button" variant="ghost" onClick={() => setOpen(false)} disabled={busy}>
              取消
            </Button>
            <Button type="submit" variant="default" disabled={busy || !name.trim()}>
              {create ? '创建' : '保存'}
            </Button>
          </div>
        </form>
      </PopoverContent>
    </Popover>
  );
}
