import type { AnswerSubmitBody } from '@aiclass/classroom-protocol';
import { describe, expect, it } from 'vitest';
import { buildExerciseStatistics } from '../../src/main/hub/exercise-statistics';
import { Lesson } from '../../src/main/hub/core/lesson';
import { choiceItem, Driver } from './driver';

const roster = ['1', '2', '3', '4'].map((seat) => ({ seat, name: `学生${seat}` }));
let sequence = 0;
function submit(d: Driver, ref: string, itemId: string, option = 'b', createdOffline = false) {
  const body: AnswerSubmitBody = {
    itemId,
    submissionId: `3f2b6c1e-8d4a-4e2b-9c1d-${String(++sequence).padStart(12, '0')}`,
    answer: { kind: 'choice', option },
    elapsedMs: 1000,
    createdOffline,
  };
  const result = d.lesson.submit(ref, body, sequence, d.now);
  expect(result.ack.status).toBe('accepted');
  for (const event of result.events) d.commit(event);
}
const stats = (d: Driver) => buildExerciseStatistics(d.lesson, roster);

describe('按次练习统计', () => {
  it('人数与份数分开；未加入不混入分母，未揭晓不提前判对错', () => {
    const d = new Driver();
    const a = d.join('1');
    const b = d.join('2');
    d.join('3');
    d.run(
      d.lesson.openItems(
        [choiceItem('itm_q001'), choiceItem('itm_q002')],
        { allowChange: true, setId: 'set_stats001' },
        d.now,
      ),
    );
    submit(d, a, 'itm_q001');
    submit(d, a, 'itm_q002');
    submit(d, b, 'itm_q001', 'a');
    expect(stats(d)[0]).toMatchObject({
      participants: 3,
      complete: 1,
      partial: 1,
      notSubmitted: 1,
      unassigned: 1,
      submitted: 3,
      pending: 3,
      missing: 3,
      right: 0,
      wrong: 0,
      rate: null,
    });
    expect(
      stats(d)[0]!.students.every((student) => student.responses.every((response) => response.answer === null)),
    ).toBe(true);
    d.run(d.lesson.closeItems(undefined, d.tick(100).now));
    d.run(d.lesson.reveal('itm_q001', {}, d.now));
    expect(stats(d)[0]).toMatchObject({ right: 1, wrong: 1, pending: 1, missing: 3, rate: 0.5 });
    d.run(d.lesson.reveal('itm_q002', {}, d.now));
    expect(stats(d)[0]).toMatchObject({ right: 2, wrong: 1, pending: 0, missing: 3, rate: 2 / 3 });
    expect(stats(d)[0]!.questions[0]).toMatchObject({ expected: 3, submitted: 2, right: 1, wrong: 1, missing: 1 });
  });
  it('每次下发独立，晚加入只进入开放中的练习，不污染已收卷历史', () => {
    const d = new Driver();
    d.join('1');
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    d.run(d.lesson.closeItems(undefined, d.tick(100).now));
    d.tick(100);
    d.join('2');
    d.run(d.lesson.openItems([choiceItem('itm_q002')], { allowChange: true }, d.now));
    const data = stats(d);
    expect(data).toHaveLength(2);
    expect(data[0]).toMatchObject({ participants: 1, missing: 1, unassigned: 3 });
    expect(data[1]).toMatchObject({ participants: 2, missing: 2 });
    expect(data[0]!.students.find((student) => student.seat === '2')!.responses[0]!.state).toBe('unassigned');
  });
  it('迟交保持已收到，老师明确计入后才进入正确率', () => {
    const d = new Driver();
    const a = d.join('1');
    const b = d.join('2');
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    d.run(d.lesson.closeItems(undefined, d.tick(100).now));
    submit(d, a, 'itm_q001', 'b', true);
    submit(d, b, 'itm_q001', 'b', true);
    expect(stats(d)[0]).toMatchObject({ submitted: 2, late: 2, rate: null });
    d.run(d.lesson.reveal('itm_q001', { countLate: new Set([a]) }, d.now));
    expect(stats(d)[0]).toMatchObject({ late: 1, right: 1, wrong: 0, rate: 1 });
  });
  it('改答取最后有效提交且不重复计数，改判/作废实时派生', () => {
    const d = new Driver();
    const a = d.join('1');
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    submit(d, a, 'itm_q001', 'a');
    submit(d, a, 'itm_q001', 'b');
    expect(stats(d)[0]).toMatchObject({ submitted: 1, pending: 1 });
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal('itm_q001', {}, d.now));
    expect(stats(d)[0]).toMatchObject({ right: 1, rate: 1 });
    d.run(
      d.lesson.correct(
        'itm_q001',
        { kind: 'choice', option: 'a', answerLabel: 'A', keyStatus: 'teacher_confirmed' },
        undefined,
        new Map(),
        d.now,
      ),
    );
    expect(stats(d)[0]).toMatchObject({ right: 0, wrong: 1, rate: 0 });
    d.run(d.lesson.voidItem('itm_q001', 'wrong_item', d.now));
    expect(stats(d)[0]).toMatchObject({ right: 0, wrong: 0, submitted: 0, missing: 0, rate: null });
    expect(stats(d)[0]!.students.find((student) => student.seat === '1')!.responses[0]!.state).toBe('voided');
  });
  it('只看分布与未核验答案不是错误，不生成虚假的正确率', () => {
    for (const key of [
      { kind: 'none', answerLabel: '', keyStatus: 'unconfirmed' } as const,
      { ...choiceItem('itm_q001').key, keyStatus: 'unconfirmed' as const },
    ]) {
      const d = new Driver();
      const a = d.join('1');
      d.run(d.lesson.openItems([{ ...choiceItem('itm_q001'), key }], { allowChange: true }, d.now));
      submit(d, a, 'itm_q001', 'a');
      d.run(d.lesson.closeItems(undefined, d.now));
      d.run(d.lesson.reveal('itm_q001', {}, d.now));
      expect(stats(d)[0]).toMatchObject({ right: 0, wrong: 0, pending: 1, rate: null });
    }
  });
  it('统计可由落盘事件原样重建，计时/焦点不改变统计版本', () => {
    const d = new Driver();
    const a = d.join('1');
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    submit(d, a, 'itm_q001');
    const revision = d.lesson.statisticsRevision;
    d.run(d.lesson.setFocus('locked', undefined, d.now));
    d.run(d.lesson.setTimer(1000, undefined, d.now));
    expect(d.lesson.statisticsRevision).toBe(revision);
    d.run(d.lesson.end(d.tick(100).now));
    const restored = Lesson.replay(d.events);
    expect(buildExerciseStatistics(restored, roster)).toEqual(stats(d));
    expect(restored.statisticsRevision).toBe(d.lesson.statisticsRevision);
  });
});
