import { Button } from '@/components/ui/button';
import { Popover, PopoverTrigger, PopoverContent } from '@/components/ui/popover';

import { useState } from 'react';
import type { PreparedIndex } from '../../../../shared/prepared';
import { run } from '../../api';

export function FolderPicker({
  index,
  selectedId,
  disabled = false,
}: {
  readonly index: PreparedIndex | undefined;
  readonly selectedId?: string;
  readonly disabled?: boolean;
}) {
  const [open, setOpen] = useState(false);
  const current = index?.folders.find((folder) => folder.id === (selectedId ?? index.activeId));
  return (
    <Popover onOpenChange={setOpen} open={open}>
      <PopoverTrigger asChild>
        <Button size="lg" variant="secondary" aria-label="保存到文件夹" disabled={disabled}>
          {current?.name ?? '备课文件夹'}
        </Button>
      </PopoverTrigger>
      <PopoverContent className="prepared-folder-popover" side="top" align="start" aria-label="选择备课文件夹">
        <div className="col">
          {index?.folders.map((folder) => (
            <Button
              key={folder.id}
              variant="secondary"
              aria-pressed={folder.id === current?.id}
              onClick={() =>
                void run({ c: 'prepared.select', folderId: folder.id }).then((ok) => {
                  if (ok) setOpen(false);
                })
              }
            >
              {folder.name}（{folder.count}）
            </Button>
          ))}
        </div>
      </PopoverContent>
    </Popover>
  );
}
