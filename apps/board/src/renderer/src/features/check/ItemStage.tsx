import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Progress } from '@/components/ui/progress';
import { Field, FieldLabel } from '@/components/ui/field';
import { Checkbox } from '@/components/ui/checkbox';
import { MathText } from '../../design/MathText';

import { lazy, Suspense, useRef, useState } from 'react';
import type { LessonView, ItemView } from '../../../../shared/board-view';
import { run } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { HoldToReveal } from '../../design/components';
import { kpName } from '../../data/knowledge-points';
import { strings } from '../../strings';
import { StudentGrid } from '../lesson/StudentGrid';
const Distribution = lazy(() => import('./Distribution').then((module) => ({ default: module.Distribution })));
import { LocalImage } from '../../design/LocalImage';

export function OpenStage({ lesson, items }: { readonly lesson: LessonView; readonly items: readonly ItemView[] }) {
  const now = useNow();
  const submitted = items.reduce((sum, item) => sum + item.submitted, 0);
  const total = lesson.counts.joined * items.length;
  const endsAt = items[0]?.timerEndsAt ?? null;
  const joined = lesson.students.filter((student) => student.ref !== null);
  const complete = joined.filter((student) => student.submittedOpen === items.length).length;
  const partial = joined.filter((student) => student.submittedOpen > 0 && student.submittedOpen < items.length).length;
  return (
    <div className="collection-layout">
      <div className="col collection-summary">
        <span className="section-label">作答进行中</span>
        <h1>
          {strings.practiceSet} <span>{items.length} 题</span>
        </h1>
        <div className="collection-count" aria-label={strings.submittedCount(submitted, total)}>
          <strong>{submitted}</strong>
          <span> / {total}</span>
        </div>
        <span className="classroom-count-label">份作答已收到</span>
        <Progress value={total ? (submitted / total) * 100 : 0} aria-label="作答提交进度" />
        <div className="collection-breakdown">
          <div>
            <strong>{complete}</strong>
            <span>全部提交</span>
          </div>
          <div>
            <strong>{partial}</strong>
            <span>部分提交</span>
          </div>
          <div>
            <strong>{joined.length - complete - partial}</strong>
            <span>未提交</span>
          </div>
        </div>
        {items.length === 1 && items[0]!.aiGenerated && <Badge variant="default">{strings.aiGenerated}</Badge>}
        {endsAt !== null && (
          <div className="collection-time">
            <span>剩余时间</span>
            <strong>{formatSeconds(endsAt - now)}</strong>
          </div>
        )}
      </div>
      <section className="classroom-students">
        <div className="section-heading">
          <h2>全班进度</h2>
          <span className="muted">{joined.length} 人参与</span>
        </div>
        <StudentGrid students={lesson.students} />
      </section>
    </div>
  );
}

export function ResultStage({ item }: { readonly item: ItemView }) {
  const revealed = item.status === 'revealed';
  const right = item.result?.right ?? 0;
  const wrong = item.result?.wrong ?? 0;
  const judged = right + wrong;
  const missing = item.privateLists.missing.length;
  const expected = item.submitted + missing;
  const pending = Math.max(0, item.submitted - judged - item.excludedLate);
  const options = item.options.filter((option) => option.text);
  return (
    <div className="result-layout">
      <section className="result-question" aria-label="题目">
        <div className="row wrap result-question-meta">
          <Badge variant="default">{item.position !== null ? strings.itemN(item.position) : '本题'}</Badge>
          <span className="muted">{strings.kinds[item.kind]}</span>
          {item.kp.length > 0 && <span className="muted">{item.kp.map(kpName).join('、')}</span>}
          {item.aiGenerated && <Badge variant="default">{strings.aiGenerated}</Badge>}
        </div>
        {item.stem !== '' && (
          <div className="stage-stem">
            <MathText text={item.stem} />
          </div>
        )}
        {item.figureUrls.map((url) => (
          <LocalImage key={url} className="stage-figure" url={url} alt="题目配图" />
        ))}
        {options.length > 0 && (
          <div className="result-options" role="list" aria-label="题目选项">
            {options.map((option) => (
              <div key={option.key} className="result-option" role="listitem">
                <span className="result-option-key">{option.key.toUpperCase()}</span>
                <MathText text={option.text} />
              </div>
            ))}
          </div>
        )}
        {!item.stem && !item.figureUrls.length && !options.length && <p className="stage-stem">现场题</p>}
      </section>
      <section className="result-responses" aria-label="本题结果">
        <div className="section-heading">
          <h2>{item.distribution ? '作答分布' : '作答概况'}</h2>
          <Badge variant="secondary">{revealed ? '已揭晓' : '已收卷'}</Badge>
        </div>
        <div className="result-headline" aria-label="本题统计">
          {judged > 0 && (
            <div>
              <strong>{Math.round((right / judged) * 100)}%</strong>
              <span>已判定正确率</span>
            </div>
          )}
          <div>
            <strong>
              {item.submitted}
              <small> / {expected}</small>
            </strong>
            <span>人已提交</span>
          </div>
        </div>
        {item.submitted > 0 && !!item.distribution?.length && (
          <Suspense fallback={<div role="status">正在读取分布…</div>}>
            <Distribution item={item} />
          </Suspense>
        )}
        {item.submitted === 0 && <p className="muted">暂无作答</p>}
        <div className="result-summary" aria-label="人数明细">
          {judged > 0 && (
            <>
              <span className="exercise-state-right">
                答对 <strong>{right}</strong>
              </span>
              <span className="exercise-state-wrong">
                答错 <strong>{wrong}</strong>
              </span>
            </>
          )}
          <span>
            未提交 <strong>{missing}</strong>
          </span>
          {revealed && pending > 0 && (
            <span>
              未判定 <strong>{pending}</strong>
            </span>
          )}
          {item.excludedLate > 0 && (
            <span>
              迟交未计入 <strong>{item.excludedLate}</strong>
            </span>
          )}
        </div>
        {!revealed && item.key.status === 'unconfirmed' && item.key.label !== '不判分' && (
          <div className="muted">{strings.keyUnconfirmed}</div>
        )}
      </section>
    </div>
  );
}

function PrivateList({ title, names }: { readonly title: string; readonly names: readonly string[] }) {
  if (names.length === 0) return null;
  return (
    <div>
      {title}（{names.length}）：{names.join('、')}
    </div>
  );
}

export function ResultActions({ item, onDone }: { readonly item: ItemView; readonly onDone: () => void }) {
  const [countLate, setCountLate] = useState(false);
  const [busy, setBusy] = useState(false);
  const pending = useRef(false);
  const revealed = item.status === 'revealed';
  const execute = async (command: Parameters<typeof run>[0]) => {
    if (pending.current) return;
    pending.current = true;
    setBusy(true);
    try {
      await run(command);
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  return (
    <>
      <div className="result-private">
        <HoldToReveal label={strings.privateHold}>
          <div className="col teacher-text">
            <div>
              {strings.answer}：<MathText text={item.key.label} />
            </div>
            <PrivateList title={strings.missing} names={item.privateLists.missing} />
            {revealed && <PrivateList title={strings.wrong} names={item.privateLists.wrong} />}
            <PrivateList title={strings.late} names={item.privateLists.late.map((late) => late.label)} />
          </div>
        </HoldToReveal>
      </div>
      {!revealed && item.late > 0 && (
        <Field orientation="horizontal">
          <Checkbox
            id="check-itemstage-1"
            checked={countLate}
            onCheckedChange={(checked) => setCountLate(checked === true)}
          />
          <FieldLabel htmlFor="check-itemstage-1">
            {strings.countLate}（{item.late}）
          </FieldLabel>
        </Field>
      )}

      {revealed ? (
        <>
          <Button
            size="lg"
            variant="secondary"
            onClick={() => void execute({ c: 'item.void', itemId: item.itemId, reason: 'wrong_key' })}
            disabled={busy}
          >
            {strings.voidItem}
          </Button>

          <Button size="lg" variant="default" onClick={onDone} disabled={busy}>
            {strings.next}
          </Button>
        </>
      ) : (
        <>
          <Button
            size="lg"
            variant="secondary"
            onClick={() => void execute({ c: 'item.void', itemId: item.itemId, reason: 'wrong_item' })}
            disabled={busy}
          >
            {strings.voidItem}
          </Button>

          <Button
            size="lg"
            variant="default"
            onClick={() =>
              void execute({
                c: 'item.reveal',
                itemId: item.itemId,
                countLate: countLate ? item.privateLists.late.map((l) => l.ref) : [],
              })
            }
            disabled={busy}
          >
            {strings.reveal}
          </Button>
        </>
      )}
    </>
  );
}
