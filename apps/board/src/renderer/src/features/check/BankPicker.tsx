// 从题库选题（课前备好的题，F 第 7.1 节）：选年级和知识点 → 翻选择题或填空题 → 勾几道 → 主进程取题、答案键和配图，
// 变成发题草稿交回出题界面。界面不联网，都经 window.board.bank 让主进程去问网关。
import { Button, Checkbox } from '@heroui/react';
import { useEffect, useState } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import type { BankListItem } from '../../../../shared/ipc-contract';
import { board, toast } from '../../api';
import { Segmented, Sheet } from '../../design/components';
import { GRADES, KNOWLEDGE_POINTS } from '../../data/knowledge-points';
import { strings } from '../../strings';

const PAGE = 20;

export function BankPicker(props: {
  /** 最多还能放几道（随堂练一组最多 8 道）。 */
  readonly room: number;
  readonly onPick: (drafts: readonly ItemDraftInput[]) => void;
  readonly onClose: () => void;
}) {
  const [grade, setGrade] = useState('grade8');
  const [kp, setKp] = useState<string | null>(null);
  const [type, setType] = useState<'choice' | 'fill'>('choice');
  const [offset, setOffset] = useState(0);
  const [page, setPage] = useState<{ total: number; problems: readonly BankListItem[] } | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [chosen, setChosen] = useState<readonly string[]>([]);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (kp === null) return undefined;
    let live = true;
    void board.bank({ q: 'list', kp, type, offset }).then((answer) => {
      if (!live) return;
      if (answer.ok && answer.q === 'list') {
        setPage({ total: answer.total, problems: answer.problems });
        setError(null);
      } else {
        setPage(null);
        setError(answer.ok ? null : answer.error);
      }
    });
    return () => {
      live = false;
    };
  }, [kp, type, offset]);

  const toggle = (id: string) =>
    setChosen(
      chosen.includes(id) ? chosen.filter((x) => x !== id) : chosen.length < props.room ? [...chosen, id] : chosen,
    );

  const add = async () => {
    setBusy(true);
    const answer = await board.bank({ q: 'prepare', ids: chosen });
    setBusy(false);
    if (!answer.ok) {
      toast(answer.error);
      return;
    }
    if (answer.q !== 'prepare') return;
    if (answer.failed.length > 0) toast(strings.bankFailed(answer.failed.length));
    if (answer.drafts.length > 0) props.onPick(answer.drafts);
  };

  return (
    <Sheet title={strings.bankPick} onClose={props.onClose}>
      <Segmented
        label={strings.kp}
        value={grade}
        options={GRADES.map((g) => ({ value: g.id, label: g.label }))}
        onChange={(next) => {
          setGrade(next);
          setKp(null);
          setPage(null);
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
          }}
        />
      )}
      {error !== null && <div className="muted">{error}</div>}
      {kp !== null && page === null && error === null && <div className="muted">{strings.bankLoading}</div>}
      {page !== null && page.problems.length === 0 && <div className="muted">{strings.bankEmpty}</div>}
      {page !== null && page.problems.length > 0 && (
        <div className="col bank-list">
          {page.problems.map((problem) => (
            <Checkbox
              key={problem.id}
              className="bank-row"
              isSelected={chosen.includes(problem.id)}
              isDisabled={!chosen.includes(problem.id) && chosen.length >= props.room}
              onChange={() => toggle(problem.id)}
            >
              <Checkbox.Content className="w-full">
                <Checkbox.Control>
                  <Checkbox.Indicator />
                </Checkbox.Control>
                <span className="grow">{problem.stem}</span>
                {problem.figures > 0 && <span className="muted">{strings.bankFigures(problem.figures)}</span>}
              </Checkbox.Content>
            </Checkbox>
          ))}
        </div>
      )}
      <div className="row">
        <Button
          isDisabled={offset === 0}
          onPress={() => {
            setOffset(Math.max(0, offset - PAGE));
            setPage(null);
          }}
          variant="tertiary"
        >
          {strings.bankPrev}
        </Button>
        <Button
          isDisabled={page === null || offset + PAGE >= page.total}
          onPress={() => {
            setOffset(offset + PAGE);
            setPage(null);
          }}
          variant="tertiary"
        >
          {strings.bankNext}
        </Button>
        <span className="grow" />
        <Button variant="primary" isDisabled={chosen.length === 0 || busy} onPress={() => void add()}>
          {strings.bankAdd(chosen.length)}
        </Button>
      </div>
    </Sheet>
  );
}
