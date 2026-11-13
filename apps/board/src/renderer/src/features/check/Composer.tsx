// 出题：检查全班（一道）和随堂练（一组 2～8 道）。题目来源：现场出题、截屏题（截下面那一页当配图）、
// 题库（课前备好的题，答案键从网关取，BankPicker）。答案老师当场设，或选"只看分布"（不判分、只记活动，D 第 6 节）。
import { Button, Card, Checkbox, Chip, Input, Label, TextField } from '@heroui/react';
import { useState } from 'react';
import type { AnswerKey, ItemKind } from '@aiclass/classroom-protocol';
import type { ItemDraftInput } from '../../../../shared/commands';
import { board, run, toast } from '../../api';
import { MultiSegmented, Segmented, Sheet } from '../../design/components';
import { GRADES, KNOWLEDGE_POINTS } from '../../data/knowledge-points';
import { strings } from '../../strings';
import { BankPicker } from './BankPicker';

const OPTION_KEYS = ['a', 'b', 'c', 'd', 'e', 'f'] as const;
const TIMERS: readonly { readonly value: string; readonly label: string }[] = [
  { value: '0', label: strings.noLimit },
  { value: '30', label: '30 秒' },
  { value: '60', label: '1 分钟' },
  { value: '120', label: '2 分钟' },
  { value: '300', label: '5 分钟' },
];

interface Draft {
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
  /** 题库的题：题目和答案键都从网关来，界面只能看、不能改。 */
  readonly bank: ItemDraftInput | null;
  /** 题库的答案没核验时，老师勾了"核对过"。 */
  readonly confirmed: boolean;
}

const emptyDraft = (source: Draft['source']): Draft => ({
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

const bankDraft = (input: ItemDraftInput): Draft => ({ ...emptyDraft('live'), kind: input.kind, bank: input });

/** 还没动过的空白题（随堂练默认给的两道）：放进题库的题时去掉。 */
const isBlank = (draft: Draft): boolean =>
  draft.bank === null &&
  draft.figureUrl === null &&
  draft.stem.trim() === '' &&
  draft.choice === null &&
  draft.multi.length === 0 &&
  draft.trueFalse === null &&
  draft.text.trim() === '' &&
  !draft.distributionOnly;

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

function toInput(draft: Draft, index: number): ItemDraftInput | null {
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

export function Composer(props: {
  readonly mode: 'check' | 'set';
  readonly initialFigure?: string | null;
  readonly onClose: () => void;
}) {
  const first = emptyDraft(props.initialFigure === undefined || props.initialFigure === null ? 'live' : 'screenshot');
  const [drafts, setDrafts] = useState<readonly Draft[]>(
    props.mode === 'set' ? [first, emptyDraft('live')] : [{ ...first, figureUrl: props.initialFigure ?? null }],
  );
  const [timer, setTimer] = useState('0');
  const [allowChange, setAllowChange] = useState(true);
  const [picking, setPicking] = useState(false);
  const kept = drafts.filter((draft) => !isBlank(draft));
  const room = props.mode === 'set' ? 8 - kept.length : 1;
  const inputs = drafts.map(toInput);
  const ready = inputs.every((input) => input !== null);

  const update = (index: number, patch: Partial<Draft>) =>
    setDrafts(drafts.map((draft, i) => (i === index ? { ...draft, ...patch } : draft)));

  return (
    <Sheet title={props.mode === 'set' ? strings.practiceSet : strings.checkClass} onClose={props.onClose}>
      {drafts.map((draft, index) => (
        <ItemEditor
          key={index}
          index={index}
          draft={draft}
          showIndex={drafts.length > 1}
          onChange={(patch) => update(index, patch)}
          onRemove={drafts.length > 2 ? () => setDrafts(drafts.filter((_, i) => i !== index)) : undefined}
        />
      ))}
      <div className="row wrap">
        {props.mode === 'set' && drafts.length < 8 && (
          <Button onPress={() => setDrafts([...drafts, emptyDraft('live')])} variant="tertiary">
            {strings.addItem}
          </Button>
        )}
        {room > 0 && (
          <Button onPress={() => setPicking(true)} variant="tertiary">
            {strings.bankPick}
          </Button>
        )}
      </div>
      {picking && (
        <BankPicker
          room={room}
          onClose={() => setPicking(false)}
          onPick={(picked) => {
            const added = picked.map(bankDraft);
            setDrafts(props.mode === 'set' ? [...kept, ...added].slice(0, 8) : added.slice(0, 1));
            setPicking(false);
          }}
        />
      )}
      <div className="row wrap">
        <div className="field">
          <span className="field-label">{strings.timer}</span>
          <Segmented label={strings.timer} value={timer} options={TIMERS} onChange={setTimer} />
        </div>
        <Checkbox isSelected={allowChange} onChange={setAllowChange}>
          <Checkbox.Content>
            <Checkbox.Control>
              <Checkbox.Indicator />
            </Checkbox.Control>
            <Label>{strings.allowChange}</Label>
          </Checkbox.Content>
        </Checkbox>
        <span className="grow" />
        <Button
          variant="primary"

          isDisabled={!ready}
          onPress={() => {
            const ok = inputs.filter((input): input is ItemDraftInput => input !== null);
            void run({
              c: 'items.open',
              drafts: ok,
              allowChange,
              timerSeconds: timer === '0' ? null : Number(timer),
            }).then((sent) => {
              if (sent) props.onClose();
            });
          }}
          className="btn-wide"
        >
          {strings.send}
        </Button>
      </div>
    </Sheet>
  );
}

function ItemEditor(props: {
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
        confirmed={draft.confirmed}
        onConfirm={(confirmed) => onChange({ confirmed })}
        onRemove={props.onRemove}
      />
    );
  }
  const hasOptions = draft.kind === 'choice' || draft.kind === 'multi_choice';
  const capture = async () => {
    const shot = await board.captureScreen();
    if (shot === null) toast('没截到屏幕');
    else onChange({ figureUrl: shot.url, source: 'screenshot' });
  };
  return (
    <Card variant="secondary">
      <Card.Content className="col">
        <div className="row wrap">
          {props.showIndex && <strong>{strings.itemN(props.index + 1)}</strong>}
          <Segmented
            label={strings.kind}
            value={draft.kind}
            options={(Object.keys(strings.kinds) as ItemKind[]).map((kind) => ({
              value: kind,
              label: strings.kinds[kind],
            }))}
            onChange={(kind) => onChange({ kind, choice: null, multi: [], trueFalse: null, text: '' })}
          />
          <span className="grow" />
          <Button onPress={() => void capture()} variant="tertiary">
            {draft.figureUrl === null ? strings.capture : strings.recapture}
          </Button>
          {props.onRemove !== undefined && (
            <Button onPress={props.onRemove} variant="tertiary">
              {strings.removeItem}
            </Button>
          )}
        </div>
        {draft.figureUrl !== null && <img className="shot-preview" src={draft.figureUrl} alt={strings.sourceScreen} />}
        <TextField
          fullWidth
          variant="secondary"
          aria-label={strings.stem}
          value={draft.stem}
          maxLength={4000}
          onChange={(stem) => onChange({ stem })}
        >
          <Input placeholder={strings.stemPlaceholder} />
        </TextField>
        {hasOptions && (
          <div className="field">
            <span className="field-label">{strings.optionCount}</span>
            <Segmented
              label={strings.optionCount}
              value={String(draft.optionCount)}
              options={['2', '3', '4', '5', '6'].map((n) => ({ value: n, label: n }))}
              onChange={(n) => onChange({ optionCount: Number(n), choice: null, multi: [] })}
            />
          </div>
        )}
        {draft.kind !== 'subjective' && (
          <div className="row wrap">
            <span className="field-label">{strings.answer}</span>
            {!draft.distributionOnly && draft.kind === 'choice' && (
              <Segmented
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
              <TextField
                variant="secondary"
                aria-label={strings.answer}
                value={draft.text}
                maxLength={200}
                onChange={(text) => onChange({ text })}
              >
                <Input placeholder={strings.answerPlaceholder} />
              </TextField>
            )}
            <Checkbox
              isSelected={draft.distributionOnly}
              onChange={(distributionOnly) => onChange({ distributionOnly })}
            >
              <Checkbox.Content>
                <Checkbox.Control>
                  <Checkbox.Indicator />
                </Checkbox.Control>
                <Label>{strings.keyNone}</Label>
              </Checkbox.Content>
            </Checkbox>
          </div>
        )}
        <div className="field">
          <span className="field-label">{strings.kp}</span>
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
        </div>
      </Card.Content>
    </Card>
  );
}

/** 题库的题：题干、配图、选项、答案（老师私密区里看）。答案没核验的可以勾"核对过"。 */
function BankItemPreview(props: {
  readonly index: number;
  readonly showIndex: boolean;
  readonly item: ItemDraftInput;
  readonly confirmed: boolean;
  readonly onConfirm: (confirmed: boolean) => void;
  readonly onRemove: (() => void) | undefined;
}) {
  const { item } = props;
  const unverified = item.key.keyStatus === 'unconfirmed';
  return (
    <Card variant="secondary">
      <Card.Content className="col">
        <div className="row wrap">
          {props.showIndex && <strong>{strings.itemN(props.index + 1)}</strong>}
          <Chip variant="soft">{strings.bankTitle}</Chip>
          <span className="grow" />
          {props.onRemove !== undefined && (
            <Button onPress={props.onRemove} variant="tertiary">
              {strings.removeItem}
            </Button>
          )}
        </div>
        <div className="bank-stem">{item.stem}</div>
        {item.figureUrls.map((url) => (
          <img key={url} className="shot-preview" src={url} alt={strings.sourceScreen} />
        ))}
        {item.options.map((option) => (
          <div key={option.key} className="muted">
            {option.key.toUpperCase()}. {option.text}
          </div>
        ))}
        <div className="row wrap">
          <span className="field-label">{strings.answer}</span>
          <span>{item.key.answerLabel}</span>
          <Chip color={unverified ? 'warning' : 'success'} variant="soft">
            {unverified ? strings.bankKeyUnverified : strings.bankKeyVerified}
          </Chip>
          {unverified && (
            <Checkbox isSelected={props.confirmed} onChange={props.onConfirm}>
              <Checkbox.Content>
                <Checkbox.Control>
                  <Checkbox.Indicator />
                </Checkbox.Control>
                <Label>{strings.bankKeyConfirm}</Label>
              </Checkbox.Content>
            </Checkbox>
          )}
        </div>
      </Card.Content>
    </Card>
  );
}
