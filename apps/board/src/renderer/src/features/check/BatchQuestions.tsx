import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Field, FieldLabel, FieldLegend, FieldSet } from '@/components/ui/field';
import { IconMinusMedium, IconPlusMedium } from '@/design/icons';
import type { ReactNode } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import { MultiSegmented, Segmented } from '../../design/components';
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
  readonly distributionOnly: boolean;
  readonly answers: readonly BatchAnswerRow[];
}

const OPTION_KEYS = ['a', 'b', 'c', 'd', 'e', 'f'] as const;
const TOUCH_KINDS: readonly TouchBatchKind[] = ['choice', 'multi_choice', 'true_false', 'subjective'];
const EMPTY_ROW: BatchAnswerRow = { choice: null, multi: [], trueFalse: null };

export function createBatchInput(count = 2): BatchInput {
  return {
    kind: 'choice',
    count,
    optionCount: 4,
    distributionOnly: false,
    answers: Array.from({ length: count }, () => EMPTY_ROW),
  };
}

function resizeAnswers(answers: readonly BatchAnswerRow[], count: number): readonly BatchAnswerRow[] {
  if (answers.length === count) return answers;
  if (answers.length > count) return answers.slice(0, count);
  return [...answers, ...Array.from({ length: count - answers.length }, () => EMPTY_ROW)];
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
        distributionOnly: value.distributionOnly || value.kind === 'subjective',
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
  const needsAnswer = value.kind !== 'subjective' && !value.distributionOnly;
  const quickCounts = (minCount === 1 ? [1, 2, 3, 4, 5, 6] : [2, 3, 4, 5, 6]).filter((n) => n <= maxCount);
  const optionList = OPTION_KEYS.slice(0, value.optionCount).map((key) => ({
    value: key,
    label: key.toUpperCase(),
  }));

  const setCount = (nextCount: number) => {
    const clamped = Math.max(minCount, Math.min(maxCount, nextCount));
    onChange({ ...value, count: clamped, answers: resizeAnswers(rows, clamped) });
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
        <FieldSet className="item-editor-option-count">
          <FieldLegend variant="label">题数</FieldLegend>
          <div className="batch-count-bar">
            <Segmented
              wrap
              label="题数"
              value={quickCounts.includes(count) ? String(count) : ''}
              options={quickCounts.map((n) => ({ value: String(n), label: String(n) }))}
              onChange={(n) => setCount(Number(n))}
            />
            <div className="batch-count-stepper" role="group" aria-label="微调题数">
              <Button
                type="button"
                variant="secondary"
                size="icon"
                aria-label="减少一题"
                disabled={count <= minCount}
                onClick={() => setCount(count - 1)}
              >
                <IconMinusMedium aria-hidden="true" />
              </Button>
              <span className="batch-count-value" aria-live="polite">
                {count} 题
              </span>
              <Button
                type="button"
                variant="secondary"
                size="icon"
                aria-label="增加一题"
                disabled={count >= maxCount}
                onClick={() => setCount(count + 1)}
              >
                <IconPlusMedium aria-hidden="true" />
              </Button>
            </div>
          </div>
        </FieldSet>

        {hasOptions && (
          <FieldSet className="item-editor-option-count">
            <FieldLegend variant="label">{strings.optionCount}</FieldLegend>
            <Segmented
              wrap
              label={strings.optionCount}
              value={String(value.optionCount)}
              options={['2', '3', '4', '5', '6'].map((n) => ({ value: n, label: n }))}
              onChange={(n) =>
                onChange({
                  ...value,
                  optionCount: Number(n),
                  answers: Array.from({ length: count }, () => EMPTY_ROW),
                })
              }
            />
          </FieldSet>
        )}

        {value.kind === 'subjective' ? (
          <div className="item-editor-settings-placeholder muted">
            将添加 {count} 道主观题，无需预设答案，学生可直接作答
          </div>
        ) : (
          <FieldSet className="item-editor-answer">
            <div className="batch-answer-header">
              <FieldLegend variant="label">{strings.answer}</FieldLegend>
              <Field orientation="horizontal" className="w-auto">
                <Checkbox
                  id="batch-distribution"
                  checked={value.distributionOnly}
                  onCheckedChange={(checked) => onChange({ ...value, distributionOnly: checked === true })}
                />
                <FieldLabel htmlFor="batch-distribution">{strings.keyNone}</FieldLabel>
              </Field>
            </div>
            {needsAnswer ? (
              <div className="batch-answer-rows" role="group" aria-label="逐题选择答案">
                {rows.map((row, index) => {
                  const label = `第 ${startNumber + index} 题`;
                  return (
                    <div key={index} className="batch-answer-row">
                      <span className="batch-answer-index">{label}</span>
                      {value.kind === 'choice' && (
                        <Segmented
                          wrap
                          label={`${label}答案`}
                          value={row.choice ?? ''}
                          options={optionList}
                          onChange={(choice) => updateRow(index, { choice })}
                        />
                      )}
                      {value.kind === 'multi_choice' && (
                        <MultiSegmented
                          label={`${label}答案`}
                          value={row.multi}
                          options={optionList}
                          onChange={(multi) => updateRow(index, { multi })}
                        />
                      )}
                      {value.kind === 'true_false' && (
                        <Segmented
                          label={`${label}答案`}
                          value={row.trueFalse === null ? '' : String(row.trueFalse)}
                          options={[
                            { value: 'true', label: strings.trueLabel },
                            { value: 'false', label: strings.falseLabel },
                          ]}
                          onChange={(v) => updateRow(index, { trueFalse: v === 'true' })}
                        />
                      )}
                    </div>
                  );
                })}
              </div>
            ) : (
              <div className="item-editor-settings-placeholder muted">将添加 {count} 道只看分布题</div>
            )}
          </FieldSet>
        )}
      </div>
    </div>
  );
}
