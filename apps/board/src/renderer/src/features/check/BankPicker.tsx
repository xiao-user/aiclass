import { Button } from '@/components/ui/button';
import { Field, FieldLabel, FieldGroup } from '@/components/ui/field';
import { Checkbox } from '@/components/ui/checkbox';
import { MathText } from '../../design/MathText';

import { useEffect, useState } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import type { BankListItem } from '../../../../shared/ipc-contract';
import { board, toast } from '../../api';
import { Segmented, Sheet } from '../../design/components';
import { GRADES, KNOWLEDGE_POINTS } from '../../data/knowledge-points';
import { strings } from '../../strings';

const PAGE = 20;
const BANK_UNAVAILABLE = '题库暂时无法读取，请重试';

export function BankPicker(props: {
  readonly room: number;
  readonly onPick: (drafts: readonly ItemDraftInput[]) => void;
  readonly onClose: () => void;
}) {
  const [grade, setGrade] = useState('grade8');
  const [kp, setKp] = useState<string | null>(null);
  const [type, setType] = useState<'choice' | 'fill'>('choice');
  const [offset, setOffset] = useState(0);
  const [retry, setRetry] = useState(0);
  const [page, setPage] = useState<{ total: number; problems: readonly BankListItem[] } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [chosen, setChosen] = useState<readonly string[]>([]);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (kp === null) return undefined;
    let live = true;
    void board.bank({ q: 'list', kp, type, offset }).then(
      (answer) => {
        if (!live) return;
        if (answer.ok && answer.q === 'list') {
          setPage({ total: answer.total, problems: answer.problems });
          setError(null);
        } else {
          setPage(null);
          setError(answer.ok ? BANK_UNAVAILABLE : answer.error);
        }
      },
      (error: unknown) => {
        if (!live) return;
        console.error('[bank list]', error);
        setPage(null);
        setError(BANK_UNAVAILABLE);
      },
    );
    return () => {
      live = false;
    };
  }, [kp, type, offset, retry]);

  const toggle = (id: string) =>
    setChosen(
      chosen.includes(id) ? chosen.filter((x) => x !== id) : chosen.length < props.room ? [...chosen, id] : chosen,
    );

  const add = async () => {
    if (busy) return;
    setBusy(true);
    const drafts: ItemDraftInput[] = [];
    let failed = 0;
    try {
      for (let index = 0; index < chosen.length; index += 8) {
        const answer = await board.bank({ q: 'prepare', ids: chosen.slice(index, index + 8) });
        if (!answer.ok) {
          toast(answer.error);
          return;
        }
        if (answer.q !== 'prepare') return;
        failed += answer.failed.length;
        drafts.push(...answer.drafts);
      }
      if (failed) toast(strings.bankFailed(failed));
      if (drafts.length) props.onPick(drafts);
    } catch (error) {
      console.error('[bank prepare]', error);
      toast(BANK_UNAVAILABLE);
    } finally {
      setBusy(false);
    }
  };

  return (
    <Sheet
      title={strings.bankPick}
      onClose={props.onClose}
      className="bank-picker dialog-surface"
      footer={
        <>
          <nav className="bank-pagination" aria-label="题目分页">
            <Button
              variant="secondary"
              onClick={() => {
                setOffset(Math.max(0, offset - PAGE));
                setPage(null);
                setError(null);
              }}
              disabled={busy || offset === 0}
            >
              {strings.bankPrev}
            </Button>
            <Button
              variant="secondary"
              onClick={() => {
                setOffset(offset + PAGE);
                setPage(null);
                setError(null);
              }}
              disabled={busy || page === null || offset + PAGE >= page.total}
            >
              {strings.bankNext}
            </Button>
          </nav>

          <div className="dialog-actions bank-actions">
            <Button variant="secondary" onClick={props.onClose} disabled={busy}>
              关闭
            </Button>
            <Button variant="default" onClick={() => void add()} disabled={chosen.length === 0 || busy}>
              {strings.bankAdd(chosen.length)}
            </Button>
          </div>
        </>
      }
    >
      <Segmented
        label={strings.kp}
        value={grade}
        options={GRADES.map((g) => ({ value: g.id, label: g.label }))}
        onChange={(next) => {
          setGrade(next);
          setKp(null);
          setOffset(0);
          setPage(null);
          setError(null);
        }}
      />
      <Segmented
        wrap
        label={strings.kp}
        value={kp ?? ''}
        options={KNOWLEDGE_POINTS.filter((point) => point.grade === grade).map((point) => ({
          value: point.id,
          label: point.name,
        }))}
        onChange={(next) => {
          setKp(next);
          setOffset(0);
          setPage(null);
          setError(null);
        }}
      />
      {kp !== null && (
        <Segmented
          label={strings.kind}
          value={type}
          options={[
            { value: 'choice', label: strings.bankChoice },
            { value: 'fill', label: strings.bankFill },
          ]}
          onChange={(next) => {
            setType(next);
            setOffset(0);
            setPage(null);
            setError(null);
          }}
        />
      )}
      {error !== null && (
        <div className="row wrap">
          <span className="muted" role="status">
            {error}
          </span>
          <Button
            variant="secondary"
            onClick={() => {
              setError(null);
              setRetry((attempt) => attempt + 1);
            }}
          >
            重试
          </Button>
        </div>
      )}
      {kp !== null && page === null && error === null && <div className="muted">{strings.bankLoading}</div>}
      {page !== null && page.problems.length === 0 && <div className="muted">{strings.bankEmpty}</div>}
      {page !== null && page.problems.length > 0 && (
        <FieldGroup className="bank-list">
          {page.problems.map((problem) => (
            <Field key={problem.id} className="bank-row" orientation="horizontal">
              <Checkbox
                id={`bank-${problem.id}`}
                checked={chosen.includes(problem.id)}
                disabled={!chosen.includes(problem.id) && chosen.length >= props.room}
                onCheckedChange={() => toggle(problem.id)}
                aria-label={problem.stem}
              />
              <FieldLabel htmlFor={`bank-${problem.id}`} className="bank-row-content">
                <span className="grow">
                  <MathText text={problem.stem} />
                  {(problem.options?.length ?? 0) > 0 && (
                    <span className="bank-options">
                      {problem.options!.map((option) => (
                        <span key={option.key}>
                          {option.key.toUpperCase()}. <MathText text={option.text} />
                        </span>
                      ))}
                    </span>
                  )}
                </span>
                {problem.figures > 0 && (
                  <span className="muted bank-figure-count">{strings.bankFigures(problem.figures)}</span>
                )}
              </FieldLabel>
            </Field>
          ))}
        </FieldGroup>
      )}
    </Sheet>
  );
}
