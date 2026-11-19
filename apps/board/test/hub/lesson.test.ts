import type { AnswerSubmitBody, Snapshot } from '@aiclass/classroom-protocol';
import { describe, expect, it } from 'vitest';
import { Lesson } from '../../src/main/hub/core/lesson';
import { Streams, project, snapshotFor } from '../../src/main/hub/core/projection';
import { Driver, choiceItem, numberItem, validator } from './driver';

let submissionCounter = 0;
function submission(
  itemId: string,
  answer: AnswerSubmitBody['answer'],
  extra: Partial<AnswerSubmitBody> = {},
): AnswerSubmitBody {
  submissionCounter += 1;
  const tail = String(submissionCounter).padStart(12, '0');
  return {
    itemId,
    submissionId: `3f2b6c1e-8d4a-4e2b-9c1d-${tail}`,
    answer,
    elapsedMs: 1000,
    createdOffline: false,
    ...extra,
  };
}

function setup() {
  const d = new Driver();
  const a = d.join('1');
  const b = d.join('2');
  return { d, a, b };
}

describe('单题：发题、提交、收卷、揭晓', () => {
  it('每个学生只收到自己的结果，rev 从 1 起连续', () => {
    const { d, a, b } = setup();
    d.run(d.lesson.setFocus('answering', undefined, d.now));
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true, timerMs: 60_000 }, d.now));
    const ra = d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'b' }), 2, d.tick(5000).now);
    const rb = d.lesson.submit(b, submission('itm_q001', { kind: 'choice', option: 'c' }), 2, d.now);
    expect(ra.ack.status).toBe('accepted');
    expect(rb.ack.status).toBe('accepted');
    for (const event of [...ra.events, ...rb.events]) d.commit(event);
    d.run(d.lesson.closeItems(undefined, d.tick(1000).now));
    d.run(d.lesson.reveal('itm_q001', {}, d.tick(1000).now));

    const revealedFor = (ref: string) => d.framesOf(ref).find((f) => f.type === 'item.revealed');
    expect(revealedFor(a)?.body).toMatchObject({
      yours: { correct: true },
      evidence: 'objective',
      key: { option: 'b' },
    });
    expect(revealedFor(b)?.body).toMatchObject({ yours: { correct: false } });
    for (const ref of [a, b]) {
      expect(d.framesOf(ref).map((f) => f.rev)).toEqual(d.framesOf(ref).map((_, i) => i + 1));
      expect(d.framesOf(ref).map((f) => f.type)).toEqual(['focus.set', 'item.opened', 'item.closed', 'item.revealed']);
    }
    expect(JSON.stringify(d.framesOf(a).find((f) => f.type === 'item.revealed')?.body)).not.toContain(b);
  });

  it('揭晓前不能揭晓：没收卷就报错（I1）', () => {
    const { d } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    expect(d.lesson.reveal('itm_q001', {}, d.now)).toEqual({ ok: false, error: 'item_not_closed' });
  });

  it('同一个 submissionId 重发：回 duplicate，不改状态（I5）', () => {
    const { d, a } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    const body = submission('itm_q001', { kind: 'choice', option: 'b' });
    for (const event of d.lesson.submit(a, body, 1, d.now).events) d.commit(event);
    const again = d.lesson.submit(a, body, 1, d.now);
    expect(again.ack.status).toBe('duplicate');
    expect(again.events).toEqual([]);
  });

  it('不许改答案时第二份回 rejected_locked；许改时以最后一份为准', () => {
    const { d, a } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: false }, d.now));
    for (const event of d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'a' }), 1, d.now).events)
      d.commit(event);
    expect(d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'b' }), 2, d.now).ack.status).toBe(
      'rejected_locked',
    );

    const e = new Driver();
    const x = e.join('3');
    e.run(e.lesson.openItems([choiceItem('itm_q002')], { allowChange: true }, e.now));
    for (const event of e.lesson.submit(x, submission('itm_q002', { kind: 'choice', option: 'a' }), 1, e.now).events)
      e.commit(event);
    for (const event of e.lesson.submit(x, submission('itm_q002', { kind: 'choice', option: 'b' }), 2, e.now).events)
      e.commit(event);
    expect(e.lesson.items.get('itm_q002')?.submissions.get(x)?.answer).toEqual({ kind: 'choice', option: 'b' });
  });

  it('作答形状不对、选项不在题目里、题不存在', () => {
    const { d, a } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    expect(d.lesson.submit(a, submission('itm_q001', { kind: 'number', text: '4' }), 1, d.now).ack.status).toBe(
      'rejected_invalid',
    );
    expect(d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'h' }), 1, d.now).ack.status).toBe(
      'rejected_invalid',
    );
    expect(d.lesson.submit(a, submission('itm_nope', { kind: 'choice', option: 'a' }), 1, d.now).ack.status).toBe(
      'rejected_unknown_item',
    );
  });

  it('收卷后：在线提交被拒；断网时生成的照收但标出来，老师决定算不算', () => {
    const { d, a, b } = setup();
    d.run(d.lesson.openItems([numberItem('itm_n001', '5/6')], { allowChange: true }, d.now));
    d.run(d.lesson.closeItems(undefined, d.tick(1000).now));
    expect(d.lesson.submit(a, submission('itm_n001', { kind: 'number', text: '5/6' }), 3, d.now).ack.status).toBe(
      'rejected_closed',
    );
    const late = d.lesson.submit(
      a,
      submission('itm_n001', { kind: 'number', text: '5/6' }, { createdOffline: true }),
      3,
      d.now,
    );
    expect(late.ack).toMatchObject({ status: 'accepted', lateAfterClose: true });
    for (const event of late.events) d.commit(event);
    const lateB = d.lesson.submit(
      b,
      submission('itm_n001', { kind: 'number', text: '0.8333333333' }, { createdOffline: true }),
      3,
      d.now,
    );
    for (const event of lateB.events) d.commit(event);

    d.run(d.lesson.reveal('itm_n001', { countLate: new Set([a]) }, d.now));
    const item = d.lesson.items.get('itm_n001')!;
    expect(item.verdicts?.get(a)).toBe(true);
    expect(item.verdicts?.get(b)).toBeNull();
    expect(
      d.lesson.submit(b, submission('itm_n001', { kind: 'number', text: '1' }, { createdOffline: true }), 4, d.now).ack
        .status,
    ).toBe('rejected_closed');
  });

  it('答案键可信才按客观作答记；主观题和未确认的答案键只记活动', () => {
    const { d } = setup();
    d.run(d.lesson.openItems([numberItem('itm_n002', '1', 'unconfirmed')], { allowChange: true }, d.now));
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal('itm_n002', {}, d.now));
    expect(d.lesson.items.get('itm_n002')?.evidence).toBe('activity_only');
    expect(Lesson.evidenceFor(choiceItem('x').item, choiceItem('x').key)).toBe('objective');
  });

  it('式子题用联网判的结果；没有联网结果就是 null', () => {
    const { d, a, b } = setup();
    const spec = {
      item: { ...numberItem('itm_e001', 'x').item, kind: 'expression' as const },
      key: { kind: 'expression' as const, text: 'x^2-1', answerLabel: '$x^2-1$', keyStatus: 'verified' as const },
    };
    d.run(d.lesson.openItems([spec], { allowChange: true }, d.now));
    for (const event of d.lesson.submit(a, submission('itm_e001', { kind: 'expression', text: '(x+1)(x-1)' }), 1, d.now)
      .events)
      d.commit(event);
    for (const event of d.lesson.submit(b, submission('itm_e001', { kind: 'expression', text: 'x^2+1' }), 1, d.now)
      .events)
      d.commit(event);
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal('itm_e001', { online: new Map([['(x+1)(x-1)', true]]) }, d.now));
    const verdicts = d.lesson.items.get('itm_e001')!.verdicts!;
    expect(verdicts.get(a)).toBe(true);
    expect(verdicts.get(b)).toBeNull();
  });

  it('揭晓后改判：每个学生收到 item.corrected，新的对错', () => {
    const { d, a } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    for (const event of d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'c' }), 1, d.now).events)
      d.commit(event);
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal('itm_q001', {}, d.now));
    d.run(
      d.lesson.correct(
        'itm_q001',
        { kind: 'choice', option: 'c', answerLabel: 'C. 6', keyStatus: 'teacher_confirmed' },
        undefined,
        new Map(),
        d.now,
      ),
    );
    const corrected = d.framesOf(a).find((f) => f.type === 'item.corrected');
    expect(corrected?.body).toMatchObject({ yours: { correct: true }, key: { option: 'c' } });
    expect(d.lesson.items.get('itm_q001')?.corrections).toBe(1);
  });
});

describe('随堂练', () => {
  it('一组题同时开，带 setId 和位置；开着题时不能再开', () => {
    const { d, a } = setup();
    d.run(
      d.lesson.openItems(
        [choiceItem('itm_s1p1'), numberItem('itm_s1p2', '5/6')],
        { allowChange: true, setId: 'set_k8m2' },
        d.now,
      ),
    );
    const opened = d.framesOf(a).filter((f) => f.type === 'item.opened');
    expect(opened.map((f) => f.body)).toMatchObject([
      { setId: 'set_k8m2', position: 1 },
      { setId: 'set_k8m2', position: 2 },
    ]);
    expect(d.lesson.openItems([choiceItem('itm_x')], { allowChange: true }, d.now)).toEqual({
      ok: false,
      error: 'item_open',
    });
    expect(new Driver().lesson.openItems([choiceItem('itm_a'), choiceItem('itm_b')], { allowChange: true }, 0)).toEqual(
      {
        ok: false,
        error: 'bad_item_count',
      },
    );
  });
});

describe('抢答', () => {
  it('亮起前按无效；第一个有效按下的抢到，别人收到 lost；再按不算', () => {
    const { d, a, b } = setup();
    d.run(d.lesson.openBuzz({ buzzId: 'buz_r1a2', armDelayMs: 1500, windowMs: 10_000, excludeWinners: false }, d.now));
    expect(d.framesOf(a).at(-1)?.body).toEqual({ buzzId: 'buz_r1a2', armInMs: 1500, eligible: true });
    expect(d.lesson.buzzPress(b, 'buz_r1a2', d.tick(1000).now).outcome).toBe('early');
    const press = d.lesson.buzzPress(b, 'buz_r1a2', d.tick(600).now);
    expect(press.outcome).toBe('won');
    for (const event of press.events) d.commit(event);
    expect(d.lesson.buzzPress(a, 'buz_r1a2', d.tick(10).now).outcome).toBe('ignored');
    expect(d.framesOf(b).at(-1)?.body).toEqual({ buzzId: 'buz_r1a2', result: 'won' });
    expect(d.framesOf(a).at(-1)?.body).toEqual({ buzzId: 'buz_r1a2', result: 'lost' });
  });

  it('抢到过的这次不参加；有题开着不能开抢答，抢答时不能发题（I9）', () => {
    const { d, a, b } = setup();
    d.run(d.lesson.openBuzz({ buzzId: 'buz_r1a2', armDelayMs: 0, windowMs: 10_000, excludeWinners: false }, d.now));
    for (const event of d.lesson.buzzPress(a, 'buz_r1a2', d.now).events) d.commit(event);
    d.run(d.lesson.openBuzz({ buzzId: 'buz_r2b3', armDelayMs: 1000, windowMs: 10_000, excludeWinners: true }, d.now));
    expect(d.framesOf(a).at(-1)?.body).toMatchObject({ eligible: false });
    expect(d.framesOf(b).at(-1)?.body).toMatchObject({ eligible: true });
    expect(d.lesson.openItems([choiceItem('itm_q100')], { allowChange: true }, d.now)).toEqual({
      ok: false,
      error: 'buzz_active',
    });
    d.run(d.lesson.closeBuzz('none', d.tick(11_000).now));
    expect(d.framesOf(b).at(-1)?.body).toEqual({ buzzId: 'buz_r2b3', result: 'none' });
    d.run(d.lesson.openItems([choiceItem('itm_q100')], { allowChange: true }, d.now));
    expect(d.lesson.openBuzz({ buzzId: 'buz_r3c4', armDelayMs: 0, windowMs: 1, excludeWinners: false }, d.now)).toEqual(
      {
        ok: false,
        error: 'item_open',
      },
    );
  });
});

describe('快照', () => {
  it('随堂练中途重连：openItems 带已交的作答（揭晓前 correct 为 null），已揭晓的带结果，抢答剩余等待', () => {
    const { d, a } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q000')], { allowChange: true }, d.now));
    for (const event of d.lesson.submit(a, submission('itm_q000', { kind: 'choice', option: 'b' }), 1, d.now).events)
      d.commit(event);
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal('itm_q000', {}, d.now));
    d.run(
      d.lesson.openItems(
        [choiceItem('itm_s1p1'), numberItem('itm_s1p2', '1')],
        { allowChange: true, setId: 'set_k8m2', timerMs: 60_000 },
        d.now,
      ),
    );
    for (const event of d.lesson.submit(a, submission('itm_s1p1', { kind: 'choice', option: 'a' }), 2, d.now).events)
      d.commit(event);
    const snapshot: Snapshot = snapshotFor(d.lesson, a, d.streams.current(a), d.tick(20_000).now);

    expect(snapshot.rev).toBe(d.framesOf(a).length);
    expect(snapshot.openItems.map((o) => o.opened.item.itemId)).toEqual(['itm_s1p1', 'itm_s1p2']);
    expect(snapshot.openItems[0]?.yours).toMatchObject({ answer: { option: 'a' }, correct: null });
    expect(snapshot.openItems[0]?.opened.timer).toEqual({ remainingMs: 40_000 });
    expect(snapshot.items.find((i) => i.itemId === 'itm_q000')?.revealed?.yours).toMatchObject({ correct: true });
    const frame = {
      v: 1,
      type: 'snapshot',
      id: '01JD3Q7Z000000000000000099',
      lessonId: d.lesson.lessonId,
      sentAt: new Date(d.now).toISOString(),
      body: snapshot,
    } as const;
    expect(validator.checkHubFrame(frame)).toBeUndefined();
  });
});

describe('回放和下课', () => {
  it('100 题整组发送、断线快照、末题提交及回放均不截断，也不提前泄露答案', () => {
    const { d, a } = setup();
    const specs = Array.from({ length: 100 }, (_, i) => choiceItem(`itm_batch${String(i).padStart(3, '0')}`));
    d.run(d.lesson.openItems(specs, { setId: 'set_batch100', allowChange: true, timerMs: 60_000 }, d.now));
    expect(d.framesOf(a).filter((frame) => frame.type === 'item.opened')).toHaveLength(100);
    const snapshot = snapshotFor(d.lesson, a, d.streams.current(a), d.now);
    expect(snapshot.openItems).toHaveLength(100);
    expect(snapshot.openItems.at(-1)?.opened.position).toBe(100);
    expect(
      validator.checkHubFrame({
        v: 1,
        type: 'snapshot',
        id: '01JD3Q7Z000000000000000099',
        lessonId: d.lesson.lessonId,
        sentAt: new Date(d.now).toISOString(),
        body: snapshot,
      }),
    ).toBeUndefined();
    expect(JSON.stringify(snapshot.openItems)).not.toContain('answerLabel');
    const submitted = d.lesson.submit(
      a,
      submission(specs[99]!.item.itemId, { kind: 'choice', option: 'b' }),
      100,
      d.now,
    );
    expect(submitted.ack.status).toBe('accepted');
    for (const event of submitted.events) d.commit(event);
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal(specs[99]!.item.itemId, {}, d.now));
    const replayed = Lesson.replay(d.events);
    expect(snapshotFor(replayed, a, d.streams.current(a), d.now)).toEqual(
      snapshotFor(d.lesson, a, d.streams.current(a), d.now),
    );
    expect(d.lesson.openItems([...specs, choiceItem('itm_overflow')], { allowChange: true }, d.now).ok).toBe(false);
  });
  it('同一串事件回放出同样的状态和同样的 rev', () => {
    const { d, a, b } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    for (const event of d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'b' }), 1, d.now).events)
      d.commit(event);
    d.run(d.lesson.closeItems(undefined, d.now));
    d.run(d.lesson.reveal('itm_q001', {}, d.now));
    d.run(d.lesson.pick(b, d.now));

    const replayed = Lesson.replay(d.events);
    const streams = new Streams();
    for (const event of d.events.slice(1)) for (const out of project(replayed, event)) streams.next(out.to);
    for (const ref of [a, b]) {
      expect(streams.current(ref)).toBe(d.streams.current(ref));
      expect(snapshotFor(replayed, ref, 0, d.now)).toEqual(snapshotFor(d.lesson, ref, 0, d.now));
    }
  });

  it('下课后不再产生事件（I6），开着的题算收卷', () => {
    const { d, a } = setup();
    d.run(d.lesson.openItems([choiceItem('itm_q001')], { allowChange: true }, d.now));
    d.run(d.lesson.end(d.now));
    expect(d.lesson.items.get('itm_q001')?.status).toBe('closed');
    expect(d.lesson.openItems([choiceItem('itm_q2')], { allowChange: true }, d.now)).toEqual({
      ok: false,
      error: 'lesson_ended',
    });
    expect(d.lesson.submit(a, submission('itm_q001', { kind: 'choice', option: 'b' }), 9, d.now).ack.status).toBe(
      'rejected_closed',
    );
    expect(d.lesson.presence(a, 'background', 'other', d.now)).toEqual([]);
  });

  it('亮屏计时：只累计停在课堂页、平板亮着的时间', () => {
    const { d, a } = setup();
    d.tick(60_000);
    for (const event of d.lesson.presence(a, 'background', 'other', d.now)) d.commit(event);
    d.tick(30_000);
    for (const event of d.lesson.presence(a, 'active', 'item', d.now)) d.commit(event);
    expect(d.lesson.students.get(a)?.activeMs).toBe(60_000);
  });
});
