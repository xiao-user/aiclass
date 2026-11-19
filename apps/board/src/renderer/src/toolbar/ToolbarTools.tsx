import { Button } from '@/components/ui/button';

import {
  closestCenter,
  DndContext,
  DragOverlay,
  KeyboardSensor,
  MouseSensor,
  TouchSensor,
  useSensor,
  useSensors,
} from '@dnd-kit/core';
import {
  arrayMove,
  horizontalListSortingStrategy,
  SortableContext,
  sortableKeyboardCoordinates,
  useSortable,
  verticalListSortingStrategy,
} from '@dnd-kit/sortable';
import { CSS } from '@dnd-kit/utilities';
import { useId, useState, type ComponentProps, type CSSProperties } from 'react';
import type { ToolbarOrientation } from '../../../shared/commands';
import type { ToolbarTool } from './tools';

export interface ToolbarButton {
  readonly tool: ToolbarTool;
  readonly label: string;
  readonly detail?: string | null;
  readonly active?: boolean;
  readonly visible?: boolean;
  readonly expanded?: boolean;
  readonly primary?: boolean;
  readonly actionDisabled: boolean;
  readonly description: string;
  readonly onClick: (button: HTMLButtonElement) => void;
}
function Content({ item }: { readonly item: ToolbarButton }) {
  return (
    <>
      <span>{item.label}</span>

      {item.detail && <span className="toolbar-tool-meta">{item.detail}</span>}
    </>
  );
}
function SortableButton({
  item,
  index,
  folded,
}: {
  readonly item: ToolbarButton;
  readonly index: number;
  readonly folded: boolean;
}) {
  const descriptionId = useId();
  const { attributes, listeners, setNodeRef, setActivatorNodeRef, transform, transition, isDragging } = useSortable({
    id: item.tool.id,
    disabled: folded,
    transition: { duration: 150, easing: 'ease-out' },
  });
  return (
    <div
      ref={setNodeRef}
      className="toolbar-slot"
      data-dragging={isDragging}
      data-tool-slot={item.tool.id}
      aria-hidden={folded && item.tool.id !== 'fold'}
      style={
        {
          '--toolbar-order': index,
          transform: CSS.Translate.toString(transform),
          transition: isDragging ? 'none' : transition,
        } as CSSProperties
      }
    >
      <Button
        {...attributes}
        {...(listeners as ComponentProps<typeof Button>)}
        onKeyDown={(event) => {
          (listeners as ComponentProps<typeof Button> | undefined)?.onKeyDown?.(event);
        }}
        ref={setActivatorNodeRef}
        variant={item.primary ? 'default' : 'secondary'}
        className="toolbar-tool"
        aria-label={item.label}
        aria-disabled={isDragging || (folded && item.tool.id !== 'fold')}
        aria-describedby={`${attributes['aria-describedby']} ${descriptionId}`}
        {...(item.active === undefined ? {} : { 'aria-pressed': item.active })}
        {...(item.expanded === undefined ? {} : { 'aria-expanded': item.expanded })}
        data-open={item.visible ?? false}
        data-tool-id={item.tool.id}
        data-action-disabled={item.actionDisabled}
        onClick={item.actionDisabled ? undefined : (event) => item.onClick(event.currentTarget)}
        disabled={isDragging || (folded && item.tool.id !== 'fold')}
      >
        <Content item={item} />
        <span id={descriptionId} className="sr-only">
          {item.description}
          {item.actionDisabled ? '；当前动作不可用，仍可长按拖动排序' : '；可长按拖动排序'}
        </span>
      </Button>
    </div>
  );
}

export function ToolbarTools(props: {
  readonly tools: ToolbarTool[];
  readonly onChange: (tools: ToolbarTool[]) => void;
  readonly buttons: ToolbarButton[];
  readonly folded: boolean;
  readonly orientation: ToolbarOrientation;
}) {
  const [activeId, setActiveId] = useState<string | null>(null);
  const active = props.buttons.find((item) => item.tool.id === activeId);
  const vertical = props.orientation === 'vertical';
  const sensors = useSensors(
    useSensor(MouseSensor, { activationConstraint: { delay: 250, tolerance: 8 } }),
    useSensor(TouchSensor, { activationConstraint: { delay: 250, tolerance: 8 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  );
  return (
    <DndContext
      sensors={sensors}
      collisionDetection={closestCenter}
      autoScroll={vertical}
      accessibility={{
        screenReaderInstructions: {
          draggable: `按空格拿起按钮，${vertical ? '上下' : '左右'}方向键换位，再按空格放下，Esc 取消。`,
        },
        announcements: {
          onDragStart: () => '已拿起按钮',
          onDragOver: ({ over }) =>
            over ? `第 ${props.tools.findIndex((tool) => tool.id === over.id) + 1} 个位置` : '移出工具区',
          onDragEnd: () => '已保存位置',
          onDragCancel: () => '已取消移动',
        },
      }}
      onDragStart={({ active }) => setActiveId(String(active.id))}
      onDragCancel={() => setActiveId(null)}
      onDragEnd={({ active, over }) => {
        setActiveId(null);
        if (over === null || active.id === over.id) return;
        const from = props.tools.findIndex((tool) => tool.id === active.id);
        const to = props.tools.findIndex((tool) => tool.id === over.id);
        if (from >= 0 && to >= 0) props.onChange(arrayMove(props.tools, from, to));
      }}
    >
      <SortableContext
        items={props.tools}
        strategy={vertical ? verticalListSortingStrategy : horizontalListSortingStrategy}
      >
        <div
          className="toolbar-tools"
          role="group"
          aria-label="工具条按钮"
          style={
            {
              '--toolbar-last-order': Math.max(...props.tools.map((tool, index) => (tool.id === 'fold' ? -1 : index))),
              '--toolbar-tracks': props.tools
                .map((tool) =>
                  props.folded && tool.id !== 'fold' ? 'minmax(0, 0fr)' : 'minmax(var(--toolbar-track-min, 0px), 1fr)',
                )
                .join(' '),
            } as CSSProperties
          }
        >
          {props.buttons.map((item, index) => (
            <SortableButton key={item.tool.id} item={item} index={index} folded={props.folded} />
          ))}
        </div>
      </SortableContext>
      <DragOverlay dropAnimation={null} adjustScale={false} className="toolbar-drag-overlay">
        {active && (
          <div aria-hidden="true" className="toolbar-drag-preview">
            <Button variant={active.primary ? 'default' : 'secondary'} className="toolbar-tool" disabled>
              <Content item={active} />
            </Button>
          </div>
        )}
      </DragOverlay>
    </DndContext>
  );
}
