import { useRef, type ReactNode } from 'react';
import { Button } from '@/components/ui/button';
import { FieldLegend, FieldSet } from '@/components/ui/field';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconCheckmark1, IconMinusMedium, IconPlusMedium, IconTrash } from '@/design/icons';
import type { ItemDraftInput } from '../../../../shared/commands';
import { Segmented } from '../../design/components';
import { strings } from '../../strings';
import { emptyDraft, toInput } from './ItemEditor';

export type TouchBatchKind = 'choice' | 'multi_choice' | 'true_false' | 'subjective';

export interface BatchAnswerRow {
  readonly choice: string | null;
  readonly multi: readonly string[];
  readonly trueFalse: boolean | null;
}

export interface BatchInput {
  readonly kind: TouchBatchKind;
  readonly count: number;
  readonly optionCount: number;
  readonly answers: readonly BatchAnswerRow[];
}

const OPTION_KEYS = ['a', 'b', 'c', 'd', 'e', 'f'] as const;
const TOUCH_KINDS: readonly TouchBatchKind[] = ['choice', 'multi_choice', 'true_false', 'subjective'];
const EMPTY_ROW: BatchAnswerRow = { choice: null, multi: [], trueFalse: null };

export function createBatchInput(
  count = 2,
  options?: {
    readonly kind?: TouchBatchKind;
    readonly optionCount?: number;
    readonly firstAnswer?: Partial<BatchAnswerRow>;
  },
): BatchInput {
  const rows: BatchAnswerRow[] = Array.from({ length: count }, (_, idx) =>
    idx === 0 && options?.firstAnswer ? { ...EMPTY_ROW, ...options.firstAnswer } : EMPTY_ROW,
  );
  return {
    kind: options?.kind ?? 'choice',
    count,
    optionCount: options?.optionCount ?? 4,
    answers: rows,
  };
}

function resizeAnswers(answers: readonly BatchAnswerRow[], count: number): readonly BatchAnswerRow[] {
  if (answers.length === count) return answers;
  if (answers.length > count) return answers.slice(0, count);
  return [...answers, ...Array.from({ length: count - answers.length }, () => EMPTY_ROW)];
}

function isRowComplete(kind: TouchBatchKind, row: BatchAnswerRow): boolean {
  if (kind === 'subjective') return true;
  if (kind === 'choice') return row.choice !== null;
  if (kind === 'multi_choice') return row.multi.length > 0;
  return row.trueFalse !== null;
}

function clampAnswersToOptionCount(answers: readonly BatchAnswerRow[], optionCount: number): readonly BatchAnswerRow[] {
  const valid = new Set<string>(OPTION_KEYS.slice(0, optionCount));
  return answers.map((row) => ({
    ...row,
    choice: row.choice !== null && valid.has(row.choice) ? row.choice : null,
    multi: row.multi.filter((key) => valid.has(key)),
  }));
}

export function buildBatchItems(
  value: BatchInput,
  room: number,
  figureUrl: string | null,
  startNumber: number,
): readonly ItemDraftInput[] {
  const total = Math.min(value.count, room);
  if (total <= 0) return [];
  const rows = resizeAnswers(value.answers, total);
  const stem = figureUrl === null ? '请对照线下题目作答' : '';
  const items: ItemDraftInput[] = [];
  for (let i = 0; i < total; i++) {
    const row = rows[i] ?? EMPTY_ROW;
    const input = toInput(
      {
        ...emptyDraft(figureUrl === null ? 'live' : 'screenshot'),
        stem,
        figureUrl,
        kind: value.kind,
        optionCount: value.optionCount,
        choice: row.choice,
        multi: row.multi,
        trueFalse: row.trueFalse,
      },
      i,
    );
    if (!input) return [];
    items.push({ ...input, printedNumber: startNumber + i });
  }
  return items;
}

export function BatchFields({
  compact = false,
  preview,
  value,
  onChange,
  room,
  minCount = 2,
  startNumber = 1,
}: {
  readonly compact?: boolean;
  readonly preview?: ReactNode;
  readonly value: BatchInput;
  readonly onChange: (value: BatchInput) => void;
  readonly room: number;
  readonly minCount?: number;
  readonly startNumber?: number;
}) {
  const maxCount = Math.max(minCount, Math.min(20, room));
  const count = Math.max(minCount, Math.min(value.count, maxCount));
  const rows = resizeAnswers(value.answers, count);
  const hasOptions = value.kind === 'choice' || value.kind === 'multi_choice';
  const optionList = OPTION_KEYS.slice(0, value.optionCount).map((key) => ({
    value: key,
    label: key.toUpperCase(),
  }));
  const completedCount = rows.filter((row) => isRowComplete(value.kind, row)).length;
  const addBtnRef = useRef<HTMLButtonElement>(null);

  const setCount = (nextCount: number, scrollIntoView = false) => {
    const clamped = Math.max(minCount, Math.min(maxCount, nextCount));
    onChange({ ...value, count: clamped, answers: resizeAnswers(rows, clamped) });
    if (scrollIntoView) {
      requestAnimationFrame(() => addBtnRef.current?.scrollIntoView({ block: 'nearest', behavior: 'smooth' }));
    }
  };

  const removeRow = (index: number) => {
    if (count <= minCount) return;
    const next = rows.filter((_, i) => i !== index);
    onChange({ ...value, count: next.length, answers: next });
  };

  const updateRow = (index: number, patch: Partial<BatchAnswerRow>) => {
    const next = rows.map((row, i) => (i === index ? { ...row, ...patch } : row));
    onChange({ ...value, count, answers: next });
  };

  return (
    <div className={compact ? 'item-editor is-compact' : 'item-editor'}>
      {preview !== undefined && <div className="item-editor-preview">{preview}</div>}

      <div className="item-editor-toolbar">
        <div className="item-editor-kind">
          <span className="item-editor-label">{strings.kind}</span>
          <Segmented
            wrap
            label={strings.kind}
            value={value.kind}
            options={TOUCH_KINDS.map((kind) => ({ value: kind, label: strings.kinds[kind] }))}
            onChange={(kind) =>
              onChange({
                ...value,
                kind,
                answers: Array.from({ length: count }, () => EMPTY_ROW),
              })
            }
          />
        </div>
      </div>

      <div className="item-editor-settings batch-editor-settings">
        {hasOptions && (
          <FieldSet className="item-editor-option-count">
            <FieldLegend variant="label">{strings.optionCount}</FieldLegend>
            <Segmented
              wrap
              label={strings.optionCount}
              value={String(value.optionCount)}
              options={['2', '3', '4', '5', '6'].map((n) => ({ value: n, label: n }))}
              onChange={(n) => {
                const nextOptionCount = Number(n);
                onChange({
                  ...value,
                  optionCount: nextOptionCount,
                  answers: clampAnswersToOptionCount(rows, nextOptionCount),
                });
              }}
            />
          </FieldSet>
        )}

        {value.kind === 'subjective' ? (
          <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-border/70 bg-slate-2/60 px-4 py-3">
            <div className="min-w-0">
              <div className="text-sm font-medium text-foreground">主观题数量</div>
              <div className="mt-0.5 text-xs text-muted-foreground">无需预设答案，学生可直接自由作答</div>
            </div>
            <div className="flex items-center gap-2" role="group" aria-label="主观题数量">
              <Button
                type="button"
                variant="outline"
                size="icon"
                aria-label="减少一题"
                disabled={count <= minCount}
                onClick={() => setCount(count - 1)}
              >
                <IconMinusMedium className="size-4" aria-hidden="true" />
              </Button>
              <span className="min-w-12 text-center text-sm font-semibold text-foreground tabular-nums">
                {count} 题
              </span>
              <Button
                type="button"
                variant="outline"
                size="icon"
                aria-label="增加一题"
                disabled={count >= maxCount}
                onClick={() => setCount(count + 1)}
              >
                <IconPlusMedium className="size-4" aria-hidden="true" />
              </Button>
            </div>
          </div>
        ) : (
          <FieldSet className="item-editor-answer">
            <div className="flex items-center justify-between gap-2">
              <FieldLegend variant="label">{strings.answer}</FieldLegend>
              <span className="text-xs font-medium text-muted-foreground tabular-nums">
                {completedCount === count
                  ? `已设 ${count}/${count} 题`
                  : `已设 ${completedCount}/${count} 题，还差 ${count - completedCount} 题`}
              </span>
            </div>
            <div className="flex flex-col gap-2" role="group" aria-label="逐题选择答案">
              {rows.map((row, index) => {
                const number = startNumber + index;
                const label = `第 ${number} 题`;
                const done = isRowComplete(value.kind, row);
                return (
                  <div
                    key={index}
                    className={`flex items-center gap-2 rounded-xl border px-3 py-2 transition-colors ${
                      done ? 'border-border/70 bg-slate-2/60' : 'border-border bg-card'
                    }`}
                  >
                    <span
                      className={`inline-flex w-14 shrink-0 items-center gap-1 text-xs font-medium whitespace-nowrap tabular-nums ${
                        done ? 'text-foreground' : 'text-muted-foreground'
                      }`}
                    >
                      {done && <IconCheckmark1 className="size-3.5 shrink-0 text-green-11" aria-hidden="true" />}
                      {label}
                    </span>
                    <div className="min-w-0 flex-1">
                      {value.kind === 'choice' && (
                        <ToggleGroup
                          type="single"
                          variant="outline"
                          spacing={1}
                          aria-label={`${label}答案`}
                          value={row.choice ?? ''}
                          onValueChange={(choice) => {
                            if (choice) updateRow(index, { choice });
                          }}
                          className="batch-answer-options flex-nowrap"
                        >
                          {optionList.map((option) => (
                            <ToggleGroupItem key={option.value} value={option.value} className="size-8 px-0">
                              {option.label}
                            </ToggleGroupItem>
                          ))}
                        </ToggleGroup>
                      )}
                      {value.kind === 'multi_choice' && (
                        <ToggleGroup
                          type="multiple"
                          variant="outline"
                          spacing={1}
                          aria-label={`${label}答案`}
                          value={[...row.multi]}
                          onValueChange={(multi) => updateRow(index, { multi })}
                          className="batch-answer-options flex-nowrap"
                        >
                          {optionList.map((option) => (
                            <ToggleGroupItem key={option.value} value={option.value} className="size-8 px-0">
                              {option.label}
                            </ToggleGroupItem>
                          ))}
                        </ToggleGroup>
                      )}
                      {value.kind === 'true_false' && (
                        <ToggleGroup
                          type="single"
                          variant="outline"
                          spacing={1}
                          aria-label={`${label}答案`}
                          value={row.trueFalse === null ? '' : String(row.trueFalse)}
                          onValueChange={(v) => {
                            if (v) updateRow(index, { trueFalse: v === 'true' });
                          }}
                          className="batch-answer-options flex-nowrap"
                        >
                          <ToggleGroupItem value="true" className="h-8 px-3">
                            {strings.trueLabel}
                          </ToggleGroupItem>
                          <ToggleGroupItem value="false" className="h-8 px-3">
                            {strings.falseLabel}
                          </ToggleGroupItem>
                        </ToggleGroup>
                      )}
                    </div>
                    <div className="flex w-8 shrink-0 justify-end">
                      {count > minCount && (
                        <Button
                          type="button"
                          variant="ghost"
                          size="icon"
                          aria-label={`删除${label}`}
                          title={`删除${label}`}
                          onClick={() => removeRow(index)}
                          className="text-muted-foreground hover:bg-red-3 hover:text-red-11"
                        >
                          <IconTrash className="size-4" aria-hidden="true" />
                        </Button>
                      )}
                    </div>
                  </div>
                );
              })}
              {count < maxCount ? (
                <Button
                  ref={addBtnRef}
                  type="button"
                  variant="outline"
                  onClick={() => setCount(count + 1, true)}
                  className="mt-0.5 w-full border-dashed"
                >
                  <IconPlusMedium className="size-4" aria-hidden="true" />
                  添加一题
                </Button>
              ) : (
                <div className="pt-1 text-center text-xs text-muted-foreground">单次最多添加 {maxCount} 题</div>
              )}
            </div>
          </FieldSet>
        )}
      </div>
    </div>
  );
}
