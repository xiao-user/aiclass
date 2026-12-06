import { Checkbox } from '@/components/ui/checkbox';
import { Field, FieldGroup, FieldLabel } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import type { ItemKind } from '@aiclass/classroom-protocol';
import type { ItemDraftInput } from '../../../../shared/commands';
import { Segmented } from '../../design/components';
import { strings } from '../../strings';
import { emptyDraft, toInput } from './ItemEditor';

interface BatchInput {
  readonly numbers: string;
  readonly answers: string;
  readonly reference: string;
  readonly kind: Exclude<ItemKind, 'subjective'>;
  readonly optionCount: number;
  readonly distributionOnly: boolean;
}

export const emptyBatch: BatchInput = {
  numbers: '',
  answers: '',
  reference: '',
  kind: 'choice',
  optionCount: 4,
  distributionOnly: false,
};

export function parseBatch(value: BatchInput, room: number, figureUrl: string | null) {
  const numbers: number[] = [];
  const invalid = (error: string) => ({ items: [], error });
  if (!value.numbers.trim()) return { items: [], error: '' };
  for (const part of value.numbers
    .trim()
    .normalize('NFKC')
    .split(/[\s,、]+/)) {
    const range = /^(\d{1,4})(?:[-–—](\d{1,4}))?$/.exec(part);
    if (!range) return invalid('题号请填写数字、范围或跳号，例如 12-15、18');
    const first = Number(range[1]);
    const last = Number(range[2] ?? first);
    if (first < 1 || last < first) return invalid('请检查题号范围');
    if (numbers.length + last - first + 1 > room) return invalid(`当前文件夹还可添加 ${room} 题`);
    for (let i = first; i <= last; i++) numbers.push(i);
  }
  if (new Set(numbers).size !== numbers.length) return invalid('有重复的题号');

  const split = value.kind === 'number' || value.kind === 'expression' ? /\r?\n/ : /[\s,、]+/;
  const answers = value.distributionOnly
    ? []
    : value.answers
        .trim()
        .split(split)
        .map((answer) => answer.trim());
  if (!value.distributionOnly && (answers.length !== numbers.length || answers.some((answer) => !answer)))
    return invalid(`请为 ${numbers.length} 道题分别填写答案`);
  const stem =
    figureUrl === null
      ? value.reference.trim()
        ? `请对照纸质教案：${value.reference.trim()}`
        : '请对照纸质教案作答'
      : '';
  const items: ItemDraftInput[] = [];
  for (const [index, printedNumber] of numbers.entries()) {
    const text = answers[index] ?? '';
    const choice = text.normalize('NFKC').toLowerCase();
    const options = 'abcdef'.slice(0, value.optionCount);
    const validChoice = choice.length === 1 && options.includes(choice);
    const validMulti = /^[a-f]+$/.test(choice) && [...choice].every((letter) => options.includes(letter));
    const trueFalse = ['对', '正确', '√', 'true', 't'].includes(choice)
      ? true
      : ['错', '错误', '×', 'false', 'f'].includes(choice)
        ? false
        : null;
    const input = toInput(
      {
        ...emptyDraft(figureUrl === null ? 'live' : 'screenshot'),
        stem,
        figureUrl,
        kind: value.kind,
        optionCount: value.optionCount,
        distributionOnly: value.distributionOnly,
        choice: validChoice ? choice : null,
        multi: validMulti ? [...new Set(choice)] : [],
        trueFalse,
        text,
      },
      index,
    );
    if (!input) return invalid(`第 ${printedNumber} 题的答案格式不正确`);
    items.push({ ...input, printedNumber });
  }
  return { items, error: '' };
}

const kinds = ['choice', 'multi_choice', 'true_false', 'number', 'expression'] as const;
const placeholders = {
  choice: '例如 A C B D',
  multi_choice: '例如 AB AC BD',
  true_false: '例如 对 错 对',
  number: '每行一个答案',
  expression: '每行一个答案',
} satisfies Record<BatchInput['kind'], string>;

export function BatchFields({
  value,
  onChange,
  paper,
  items,
  error,
}: {
  readonly value: BatchInput;
  readonly onChange: (value: BatchInput) => void;
  readonly paper: boolean;
  readonly items: readonly ItemDraftInput[];
  readonly error: string;
}) {
  return (
    <FieldGroup className="batch-question-fields">
      {paper && (
        <Field>
          <FieldLabel htmlFor="batch-reference">教案名称或页码（选填）</FieldLabel>
          <Input
            id="batch-reference"
            value={value.reference}
            maxLength={100}
            placeholder="例如 分数运算 · 第 3 页"
            onChange={(event) => onChange({ ...value, reference: event.target.value })}
          />
        </Field>
      )}
      <Field>
        <FieldLabel htmlFor="batch-numbers">题号</FieldLabel>
        <Input
          id="batch-numbers"
          value={value.numbers}
          placeholder="例如 12-15、18"
          onChange={(event) => onChange({ ...value, numbers: event.target.value })}
        />
      </Field>
      <Field>
        <Segmented
          wrap
          label="题型"
          value={value.kind}
          options={kinds.map((kind) => ({ value: kind, label: strings.kinds[kind] }))}
          onChange={(kind) => onChange({ ...value, kind })}
        />
      </Field>
      {(value.kind === 'choice' || value.kind === 'multi_choice') && (
        <Field orientation="horizontal">
          <span>选项数</span>
          <Segmented
            label="选项数"
            value={String(value.optionCount)}
            options={['2', '3', '4', '5', '6'].map((count) => ({ value: count, label: count }))}
            onChange={(count) => onChange({ ...value, optionCount: Number(count) })}
          />
        </Field>
      )}
      <Field orientation="horizontal">
        <Checkbox
          id="batch-distribution"
          checked={value.distributionOnly}
          onCheckedChange={(checked) => onChange({ ...value, distributionOnly: checked === true })}
        />
        <FieldLabel htmlFor="batch-distribution">只看分布</FieldLabel>
      </Field>
      {!value.distributionOnly && (
        <Field>
          <FieldLabel htmlFor="batch-answers">按题号顺序填写答案</FieldLabel>
          <Textarea
            id="batch-answers"
            rows={2}
            aria-invalid={!!error && !!value.answers}
            value={value.answers}
            placeholder={placeholders[value.kind]}
            onChange={(event) => onChange({ ...value, answers: event.target.value })}
          />
        </Field>
      )}
      {error && (value.answers || value.distributionOnly) && (
        <p role="status" className="text-destructive">
          {error}
        </p>
      )}
      {!!items.length && (
        <ul className="batch-question-preview" aria-label="题号与答案预览">
          {items.map((item) => (
            <li key={item.printedNumber}>
              第 {item.printedNumber} 题 <strong>{item.key.answerLabel || '只看分布'}</strong>
            </li>
          ))}
        </ul>
      )}
    </FieldGroup>
  );
}
