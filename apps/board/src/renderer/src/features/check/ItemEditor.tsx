import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import { Badge } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { Field, FieldLabel, FieldGroup, FieldSet, FieldLegend } from '@/components/ui/field';
import { Checkbox } from '@/components/ui/checkbox';
import { MathText } from '../../design/MathText';

import { useState, type ReactNode } from 'react';
import type { AnswerKey, ItemKind } from '@aiclass/classroom-protocol';
import type { ItemDraftInput } from '../../../../shared/commands';
import { captureScreen } from '../../api';
import { MultiSegmented, Segmented } from '../../design/components';
import { GRADES, KNOWLEDGE_POINTS } from '../../data/knowledge-points';
import { strings } from '../../strings';
import { LocalImage } from '../../design/LocalImage';

const OPTION_KEYS = ['a', 'b', 'c', 'd', 'e', 'f'] as const;
export interface Draft {
  readonly source: 'live' | 'screenshot';
  readonly kind: ItemKind;
  readonly stem: string;
  readonly optionCount: number;
  readonly figureUrl: string | null;
  readonly choice: string | null;
  readonly multi: readonly string[];
  readonly trueFalse: boolean | null;
  readonly text: string;
  readonly distributionOnly: boolean;
  readonly kp: readonly string[];
  readonly bank: ItemDraftInput | null;
  readonly confirmed: boolean;
}

export const emptyDraft = (source: Draft['source']): Draft => ({
  source,
  kind: 'choice',
  stem: '',
  optionCount: 4,
  figureUrl: null,
  choice: null,
  multi: [],
  trueFalse: null,
  text: '',
  distributionOnly: false,
  kp: [],
  bank: null,
  confirmed: false,
});

export function fromPrepared(input: ItemDraftInput): Draft {
  if (input.source !== 'screenshot' && input.source !== 'teacher')
    return {
      ...emptyDraft('live'),
      kind: input.kind,
      bank: input,
      confirmed: input.key.keyStatus === 'teacher_confirmed',
    };
  const key = input.key;
  return {
    ...emptyDraft(input.source === 'screenshot' ? 'screenshot' : 'live'),
    kind: input.kind,
    stem: input.stem,
    optionCount: input.options.length || 4,
    figureUrl: input.figureUrls[0] ?? null,
    kp: input.kp,
    choice: key.kind === 'choice' ? key.option : null,
    multi: key.kind === 'multi_choice' ? key.options : [],
    trueFalse: key.kind === 'true_false' ? key.value : null,
    text: key.kind === 'number' || key.kind === 'expression' ? key.text : '',
    distributionOnly: key.kind === 'none',
  };
}

function keyOf(draft: Draft): AnswerKey | null {
  const unconfirmed = { kind: 'none', answerLabel: '', keyStatus: 'unconfirmed' } as const;
  if (draft.distributionOnly || draft.kind === 'subjective') return unconfirmed;
  const status = 'teacher_confirmed' as const;
  switch (draft.kind) {
    case 'choice':
      return draft.choice === null
        ? null
        : { kind: 'choice', option: draft.choice, answerLabel: draft.choice.toUpperCase(), keyStatus: status };
    case 'multi_choice':
      return draft.multi.length === 0
        ? null
        : {
            kind: 'multi_choice',
            options: [...draft.multi].sort(),
            answerLabel: [...draft.multi].sort().join('、').toUpperCase(),
            keyStatus: status,
          };
    case 'true_false':
      return draft.trueFalse === null
        ? null
        : {
            kind: 'true_false',
            value: draft.trueFalse,
            answerLabel: draft.trueFalse ? strings.trueLabel : strings.falseLabel,
            keyStatus: status,
          };
    case 'number':
    case 'expression':
      return draft.text.trim() === ''
        ? null
        : { kind: draft.kind, text: draft.text.trim(), answerLabel: draft.text.trim(), keyStatus: status };
  }
}

export function toInput(draft: Draft, index: number): ItemDraftInput | null {
  if (draft.bank !== null) {
    const bank = draft.bank;
    return draft.confirmed && bank.key.keyStatus === 'unconfirmed'
      ? { ...bank, key: { ...bank.key, keyStatus: 'teacher_confirmed' } }
      : bank;
  }
  const key = keyOf(draft);
  if (key === null) return null;
  const hasOptions = draft.kind === 'choice' || draft.kind === 'multi_choice';
  return {
    kind: draft.kind,
    source: draft.source === 'screenshot' ? 'screenshot' : 'teacher',
    problemId: `${draft.source === 'screenshot' ? 'shot' : 'live'}-${Date.now().toString(36)}-${index}`,
    problemType: hasOptions ? 'choice' : draft.kind === 'subjective' ? 'solve' : 'fill',
    stem: draft.stem,
    options: hasOptions ? OPTION_KEYS.slice(0, draft.optionCount).map((key) => ({ key, text: '' })) : [],
    figureUrls: draft.figureUrl === null ? [] : [draft.figureUrl],
    kp: draft.kp,
    difficulty: 2,
    aiGenerated: false,
    key,
  };
}

export function ItemEditor(props: {
  readonly compact?: boolean;
  readonly plain?: boolean;
  readonly figureSize?: { readonly width: number; readonly height: number };
  readonly preview?: ReactNode;
  readonly index: number;
  readonly draft: Draft;
  readonly showIndex: boolean;
  readonly onChange: (patch: Partial<Draft>) => void;
  readonly onRemove: (() => void) | undefined;
}) {
  const { draft, onChange } = props;
  const [grade, setGrade] = useState('grade8');
  if (draft.bank !== null) {
    return (
      <BankItemPreview
        index={props.index}
        showIndex={props.showIndex}
        item={draft.bank}
        plain={props.plain ?? false}
        confirmed={draft.confirmed}
        onConfirm={(confirmed) => onChange({ confirmed })}
        onRemove={props.onRemove}
      />
    );
  }
  const hasOptions = draft.kind === 'choice' || draft.kind === 'multi_choice';
  const capture = async () => {
    const shot = await captureScreen(false);
    if (shot) onChange({ figureUrl: shot.url, source: 'screenshot' });
  };
  return (
    <EditorSurface plain={props.plain ?? false}>
      <div className={props.compact ? 'item-editor is-compact' : 'item-editor'}>
        {(props.preview !== undefined || draft.figureUrl !== null) && (
          <div className="item-editor-preview">
            {props.preview !== undefined ? (
              props.preview
            ) : draft.figureUrl!.startsWith('/files/') ? (
              <LocalImage
                className="shot-preview"
                url={draft.figureUrl!}
                alt={strings.sourceScreen}
                {...(props.figureSize === undefined ? {} : { dimensions: props.figureSize })}
              />
            ) : (
              <img className="shot-preview" src={draft.figureUrl!} alt={strings.sourceScreen} />
            )}
          </div>
        )}

        <div className="item-editor-toolbar">
          <div className="item-editor-kind">
            {props.showIndex && <strong>{strings.itemN(props.index + 1)}</strong>}
            <span className="item-editor-label">{strings.kind}</span>
            <Segmented
              wrap
              label={strings.kind}
              value={draft.kind}
              options={(Object.keys(strings.kinds) as ItemKind[]).map((kind) => ({
                value: kind,
                label: strings.kinds[kind],
              }))}
              onChange={(kind) => onChange({ kind, choice: null, multi: [], trueFalse: null, text: '' })}
            />
          </div>
          <span className="grow" />
          <div className="item-editor-tools">
            {!props.compact && (
              <Button variant="secondary" onClick={() => void capture()}>
                {draft.figureUrl === null ? strings.capture : strings.recapture}
              </Button>
            )}
            {props.onRemove !== undefined && (
              <Button variant="secondary" onClick={props.onRemove}>
                {strings.removeItem}
              </Button>
            )}
          </div>
        </div>

        {!props.compact && (
          <Field>
            <FieldLabel htmlFor="input-itemeditor-1">{strings.stem}</FieldLabel>
            <Textarea
              value={draft.stem}
              maxLength={4000}
              rows={3}
              onChange={(event) => onChange({ stem: event.target.value })}
              placeholder={strings.stemPlaceholder}
              id="input-itemeditor-1"
            />
          </Field>
        )}

        <div className="item-editor-settings">
          {hasOptions && (
            <FieldSet className="item-editor-option-count">
              <FieldLegend variant="label">{strings.optionCount}</FieldLegend>
              <Segmented
                wrap
                label={strings.optionCount}
                value={String(draft.optionCount)}
                options={['2', '3', '4', '5', '6'].map((n) => ({ value: n, label: n }))}
                onChange={(n) => onChange({ optionCount: Number(n), choice: null, multi: [] })}
              />
            </FieldSet>
          )}
          {draft.kind === 'subjective' ? (
            <div className="item-editor-settings-placeholder muted">主观题无需预设答案，学生可直接作答</div>
          ) : (
            <FieldSet className="item-editor-answer">
              <FieldLegend variant="label">{strings.answer}</FieldLegend>
              <div className="item-editor-answer-row">
                {!draft.distributionOnly && draft.kind === 'choice' && (
                  <Segmented
                    wrap
                    label={strings.answer}
                    value={draft.choice ?? ''}
                    options={OPTION_KEYS.slice(0, draft.optionCount).map((key) => ({
                      value: key,
                      label: key.toUpperCase(),
                    }))}
                    onChange={(choice) => onChange({ choice })}
                  />
                )}
                {!draft.distributionOnly && draft.kind === 'multi_choice' && (
                  <MultiSegmented
                    label={strings.answer}
                    value={draft.multi}
                    options={OPTION_KEYS.slice(0, draft.optionCount).map((key) => ({
                      value: key,
                      label: key.toUpperCase(),
                    }))}
                    onChange={(multi) => onChange({ multi })}
                  />
                )}
                {!draft.distributionOnly && draft.kind === 'true_false' && (
                  <Segmented
                    label={strings.answer}
                    value={draft.trueFalse === null ? '' : String(draft.trueFalse)}
                    options={[
                      { value: 'true', label: strings.trueLabel },
                      { value: 'false', label: strings.falseLabel },
                    ]}
                    onChange={(value) => onChange({ trueFalse: value === 'true' })}
                  />
                )}
                {!draft.distributionOnly && (draft.kind === 'number' || draft.kind === 'expression') && (
                  <Input
                    aria-label={strings.answer}
                    value={draft.text}
                    maxLength={200}
                    onChange={(event) => onChange({ text: event.target.value })}
                    placeholder={strings.answerPlaceholder}
                    id="input-itemeditor-2"
                  />
                )}
                <Field orientation="horizontal" className="w-auto">
                  <Checkbox
                    id="check-itemeditor-3"
                    checked={draft.distributionOnly}
                    onCheckedChange={(checked) => onChange({ distributionOnly: checked === true })}
                  />
                  <FieldLabel htmlFor="check-itemeditor-3">{strings.keyNone}</FieldLabel>
                </Field>
              </div>
            </FieldSet>
          )}
        </div>

        {!props.compact && (
          <FieldSet className="item-editor-knowledge">
            <FieldLegend variant="label">{strings.kp}</FieldLegend>
            <Segmented
              label={strings.kp}
              value={grade}
              options={GRADES.map((g) => ({ value: g.id, label: g.label }))}
              onChange={setGrade}
            />
            <MultiSegmented
              label={strings.kp}
              value={draft.kp}
              options={KNOWLEDGE_POINTS.filter((point) => point.grade === grade).map((point) => ({
                value: point.id,
                label: point.name,
                disabled: !draft.kp.includes(point.id) && draft.kp.length >= 3,
              }))}
              onChange={(kp) => onChange({ kp })}
            />
          </FieldSet>
        )}
      </div>
    </EditorSurface>
  );
}

function BankItemPreview(props: {
  readonly index: number;
  readonly showIndex: boolean;
  readonly item: ItemDraftInput;
  readonly plain: boolean;
  readonly confirmed: boolean;
  readonly onConfirm: (confirmed: boolean) => void;
  readonly onRemove: (() => void) | undefined;
}) {
  const { item } = props;
  const unverified = item.key.keyStatus === 'unconfirmed';
  return (
    <EditorSurface plain={props.plain}>
      <div className="row wrap">
        {props.showIndex && <strong>{strings.itemN(props.index + 1)}</strong>}
        <Badge variant="secondary">{strings.bankTitle}</Badge>
        <span className="grow" />
        {props.onRemove !== undefined && (
          <Button variant="secondary" onClick={props.onRemove}>
            {strings.removeItem}
          </Button>
        )}
      </div>
      <div className="bank-stem">
        <MathText text={item.stem} />
      </div>
      {item.figureUrls.map((url) => (
        <LocalImage key={url} className="shot-preview" url={url} alt={strings.sourceScreen} />
      ))}
      {item.options.map((option) => (
        <div key={option.key} className="muted">
          {option.key.toUpperCase()}. <MathText text={option.text} />
        </div>
      ))}
      <div className="row wrap">
        <span className="field-label">{strings.answer}</span>
        <MathText text={item.key.answerLabel} />
        <Badge variant={unverified ? 'warning' : 'success'}>
          {unverified ? strings.bankKeyUnverified : strings.bankKeyVerified}
        </Badge>
        {unverified && (
          <Field orientation="horizontal" className="w-auto">
            <Checkbox
              id="check-itemeditor-4"
              checked={props.confirmed}
              onCheckedChange={(checked) => props.onConfirm(checked === true)}
            />
            <FieldLabel htmlFor="check-itemeditor-4">{strings.bankKeyConfirm}</FieldLabel>
          </Field>
        )}
      </div>
    </EditorSurface>
  );
}

function EditorSurface({ plain, children }: { readonly plain: boolean; readonly children: ReactNode }) {
  return plain ? (
    children
  ) : (
    <Card>
      <CardContent>
        <FieldGroup>{children}</FieldGroup>
      </CardContent>
    </Card>
  );
}
