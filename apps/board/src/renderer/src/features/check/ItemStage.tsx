// 一道题（或一组题）的全过程：作答中（只显示已交人数和倒计时）→ 收卷（匿名分布）→ 揭晓（对错、改判、作废）。
// 答案和名单在私密区，按住才显示。
import { Button, Checkbox, Chip, Label } from '@heroui/react';
import { useState } from 'react';
import type { LessonView, ItemView } from '../../../../shared/board-view';
import { run } from '../../api';
import { formatSeconds, useNow } from '../../design/clock';
import { HoldToReveal } from '../../design/components';
import { kpName } from '../../data/knowledge-points';
import { strings } from '../../strings';
import { StudentGrid } from '../lesson/StudentGrid';
import { Distribution } from './Distribution';

export function OpenStage({ lesson, items }: { readonly lesson: LessonView; readonly items: readonly ItemView[] }) {
  const now = useNow();
  const submitted = items.reduce((sum, item) => sum + item.submitted, 0);
  const total = lesson.counts.joined * items.length;
  const endsAt = items[0]?.timerEndsAt ?? null;
  return (
    <div className="stage-split">
      <div className="col stage-main">
        <div className="row">
          {items.length === 1 && items[0]!.aiGenerated && (
            <Chip color="accent" variant="soft">
              {strings.aiGenerated}
            </Chip>
          )}
          <span className="muted">{items.length > 1 ? strings.practiceSet : strings.checkClass}</span>
        </div>
        <div className="display-text">{strings.submittedCount(submitted, total)}</div>
        {endsAt !== null && <div className="class-text">{formatSeconds(endsAt - now)}</div>}
        <div className="row">
          <Button variant="primary" onPress={() => void run({ c: 'items.close' })} className="btn-wide">
            {strings.collect}
          </Button>
        </div>
      </div>
      <div className="grow">
        <StudentGrid students={lesson.students} />
      </div>
    </div>
  );
}

export function ResultStage(props: {
  readonly lesson: LessonView;
  readonly item: ItemView;
  readonly onDone: () => void;
}) {
  const { item, lesson } = props;
  const [countLate, setCountLate] = useState(false);
  const revealed = item.status === 'revealed';
  return (
    <div className="stage-split">
      <div className="col stage-main">
        <div className="row wrap">
          {item.aiGenerated && (
            <Chip color="accent" variant="soft">
              {strings.aiGenerated}
            </Chip>
          )}
          {item.position !== null && <span className="muted">{strings.itemN(item.position)}</span>}
          {item.kp.length > 0 && <span className="muted">{item.kp.map(kpName).join('、')}</span>}
        </div>
        {item.stem !== '' && <div className="stage-stem">{item.stem}</div>}
        {item.figureUrls.length > 0 && <img className="stage-figure" src={item.figureUrls[0]} alt="" />}
        {item.distribution === null ? (
          <div className="class-text">{strings.submittedCount(item.submitted, lesson.counts.joined)}</div>
        ) : (
          <Distribution item={item} />
        )}
        {revealed && item.result !== null && item.result.right + item.result.wrong > 0 && (
          <div className="class-text">
            {strings.rightCount(item.result.right, item.result.right + item.result.wrong)}
          </div>
        )}
        {!revealed && item.key.status === 'unconfirmed' && item.key.label !== '不判分' && (
          <div className="muted">{strings.keyUnconfirmed}</div>
        )}
        <div className="row wrap">
          {!revealed && item.late > 0 && (
            <Checkbox isSelected={countLate} onChange={setCountLate}>
              <Checkbox.Content>
                <Checkbox.Control>
                  <Checkbox.Indicator />
                </Checkbox.Control>
                <Label>
                  {strings.countLate}（{item.late}）
                </Label>
              </Checkbox.Content>
            </Checkbox>
          )}
          <span className="grow" />
          {revealed ? (
            <>
              <Button
                onPress={() => void run({ c: 'item.void', itemId: item.itemId, reason: 'wrong_key' })}
                variant="tertiary"
              >
                {strings.voidItem}
              </Button>
              <Button variant="primary" onPress={props.onDone} className="btn-wide">
                {strings.next}
              </Button>
            </>
          ) : (
            <>
              <Button
                onPress={() => void run({ c: 'item.void', itemId: item.itemId, reason: 'wrong_item' })}
                variant="tertiary"
              >
                {strings.voidItem}
              </Button>
              <Button
                variant="primary"

                onPress={() =>
                  void run({
                    c: 'item.reveal',
                    itemId: item.itemId,
                    countLate: countLate ? item.privateLists.late.map((l) => l.ref) : [],
                  })
                }
                className="btn-wide"
              >
                {strings.reveal}
              </Button>
            </>
          )}
        </div>
      </div>
      <div className="col private-col">
        <HoldToReveal label={strings.privateHold}>
          <div className="col teacher-text">
            <div>
              {strings.answer}：{item.key.label}
            </div>
            <PrivateList title={strings.missing} names={item.privateLists.missing} />
            {revealed && <PrivateList title={strings.wrong} names={item.privateLists.wrong} />}
            {item.privateLists.late.length > 0 && (
              <PrivateList title={strings.late} names={item.privateLists.late.map((l) => l.label)} />
            )}
          </div>
        </HoldToReveal>
      </div>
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
