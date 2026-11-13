// 性质测试：随机生成老师和学生的操作序列，验证 F 第 6 节的不变量。
// I4 用一个简化的"学生端归并器"验证：任意时刻的快照 + 之后的事件 ≡ 最后的快照。
import type { AnswerSubmitBody, HubEventFrame, Snapshot } from '@aiclass/classroom-protocol';
import fc from 'fast-check';
import { describe, expect, it } from 'vitest';
import { Lesson } from '../../src/main/hub/core/lesson';
import { snapshotFor } from '../../src/main/hub/core/projection';
import { Driver, choiceItem, numberItem } from './driver';

type Action =
  | { a: 'join'; seat: number }
  | { a: 'open'; n: number; allowChange: boolean; number: boolean; timer: boolean }
  | { a: 'submit'; student: number; option: 'a' | 'b' | 'c'; offline: boolean; resend: boolean }
  | { a: 'close' }
  | { a: 'reveal'; countLate: boolean }
  | { a: 'correct' }
  | { a: 'void' }
  | { a: 'buzzOpen'; exclude: boolean; arm: number }
  | { a: 'buzzPress'; student: number }
  | { a: 'buzzClose' }
  | { a: 'pick'; student: number }
  | { a: 'view'; student: number }
  | { a: 'unview' }
  | { a: 'share'; student: number }
  | { a: 'unshare' }
  | { a: 'focus'; mode: 'locked' | 'answering' | 'free' }
  | { a: 'presence'; student: number; active: boolean }
  | { a: 'signal'; student: number; on: boolean }
  | { a: 'tick'; ms: number }
  | { a: 'end' };

const student = fc.integer({ min: 0, max: 5 });
const actionArb: fc.Arbitrary<Action> = fc.oneof(
  { weight: 3, arbitrary: fc.record({ a: fc.constant('join' as const), seat: fc.integer({ min: 1, max: 6 }) }) },
  {
    weight: 3,
    arbitrary: fc.record({
      a: fc.constant('open' as const),
      n: fc.integer({ min: 1, max: 3 }),
      allowChange: fc.boolean(),
      number: fc.boolean(),
      timer: fc.boolean(),
    }),
  },
  {
    weight: 6,
    arbitrary: fc.record({
      a: fc.constant('submit' as const),
      student,
      option: fc.constantFrom('a' as const, 'b' as const, 'c' as const),
      offline: fc.boolean(),
      resend: fc.boolean(),
    }),
  },
  { weight: 2, arbitrary: fc.constant({ a: 'close' as const }) },
  { weight: 2, arbitrary: fc.record({ a: fc.constant('reveal' as const), countLate: fc.boolean() }) },
  { weight: 1, arbitrary: fc.constant({ a: 'correct' as const }) },
  { weight: 1, arbitrary: fc.constant({ a: 'void' as const }) },
  {
    weight: 2,
    arbitrary: fc.record({
      a: fc.constant('buzzOpen' as const),
      exclude: fc.boolean(),
      arm: fc.integer({ min: 0, max: 3000 }),
    }),
  },
  { weight: 3, arbitrary: fc.record({ a: fc.constant('buzzPress' as const), student }) },
  { weight: 1, arbitrary: fc.constant({ a: 'buzzClose' as const }) },
  { weight: 1, arbitrary: fc.record({ a: fc.constant('pick' as const), student }) },
  { weight: 1, arbitrary: fc.record({ a: fc.constant('view' as const), student }) },
  { weight: 1, arbitrary: fc.constant({ a: 'unview' as const }) },
  { weight: 1, arbitrary: fc.record({ a: fc.constant('share' as const), student }) },
  { weight: 1, arbitrary: fc.constant({ a: 'unshare' as const }) },
  {
    weight: 1,
    arbitrary: fc.record({
      a: fc.constant('focus' as const),
      mode: fc.constantFrom('locked' as const, 'answering' as const, 'free' as const),
    }),
  },
  { weight: 1, arbitrary: fc.record({ a: fc.constant('presence' as const), student, active: fc.boolean() }) },
  { weight: 1, arbitrary: fc.record({ a: fc.constant('signal' as const), student, on: fc.boolean() }) },
  { weight: 3, arbitrary: fc.record({ a: fc.constant('tick' as const), ms: fc.integer({ min: 1, max: 4000 }) }) },
  { weight: 1, arbitrary: fc.constant({ a: 'end' as const }) },
);

/** 学生端看得见的状态（只取可比较的部分）。 */
interface ClientView {
  focus: string;
  open: string[];
  states: Record<string, string>;
  correct: Record<string, boolean | null>;
  viewed: boolean;
  shared: boolean;
  buzz: string | null;
}

function fromSnapshot(snapshot: Snapshot): ClientView {
  return {
    focus: snapshot.focus.mode,
    open: snapshot.openItems.map((item) => item.opened.item.itemId),
    states: Object.fromEntries(snapshot.items.map((item) => [item.itemId, item.state])),
    correct: Object.fromEntries(
      snapshot.items
        .filter((item) => item.revealed !== undefined)
        .map((item) => [item.itemId, item.revealed!.yours.correct]),
    ),
    viewed: snapshot.beingViewed,
    shared: snapshot.shared,
    buzz: snapshot.buzz?.buzzId ?? null,
  };
}

function applyFrame(view: ClientView, frame: HubEventFrame): void {
  switch (frame.type) {
    case 'focus.set':
      view.focus = frame.body.mode;
      return;
    case 'item.opened':
      view.open.push(frame.body.item.itemId);
      view.states[frame.body.item.itemId] = 'open';
      return;
    case 'item.closed':
      view.open = view.open.filter((id) => id !== frame.body.itemId);
      view.states[frame.body.itemId] = 'closed';
      return;
    case 'item.revealed':
    case 'item.corrected':
      view.states[frame.body.itemId] = 'revealed';
      view.correct[frame.body.itemId] = frame.body.yours.correct;
      return;
    case 'item.voided':
      // 作废的题不再保留结果（学生端同时删掉错题本里那条）
      view.open = view.open.filter((id) => id !== frame.body.itemId);
      view.states[frame.body.itemId] = 'voided';
      delete view.correct[frame.body.itemId];
      return;
    case 'view.started':
      view.viewed = true;
      return;
    case 'view.stopped':
      view.viewed = false;
      return;
    case 'share.started':
      view.shared = true;
      return;
    case 'share.stopped':
      view.shared = false;
      return;
    case 'buzz.opened':
      view.buzz = frame.body.buzzId;
      return;
    case 'buzz.closed':
      view.buzz = null;
      return;
    case 'lesson.ended':
      for (const id of view.open) view.states[id] = 'closed';
      view.open = [];
      view.viewed = false;
      view.shared = false;
      view.buzz = null;
      return;
    default:
      return;
  }
}

function runActions(actions: readonly Action[]) {
  const d = new Driver();
  const refs: string[] = [];
  const checkpoints: { ref: string; snapshot: Snapshot }[] = [];
  const lastSubmission = new Map<string, AnswerSubmitBody>();
  let itemCounter = 0;
  let submissionCounter = 0;
  let buzzCounter = 0;
  const refAt = (index: number) => refs[index % Math.max(1, refs.length)];

  for (const action of actions) {
    const now = d.now;
    const attempt = (decision: ReturnType<Lesson['end']>) => {
      if (decision.ok) for (const event of decision.events) d.commit(event);
    };
    switch (action.a) {
      case 'join': {
        const seat = String(action.seat);
        if (![...d.lesson.students.values()].some((s) => s.seat === seat)) {
          const decision = d.lesson.join(
            {
              ref: `stu_seat${seat.padStart(3, '0')}x`,
              seat,
              installId: `i${seat}`,
              platform: 'android',
              appVersion: '1',
              focus: 'pinning',
            },
            now,
          );
          if (decision.ok) {
            for (const event of decision.events) d.commit(event);
            refs.push(`stu_seat${seat.padStart(3, '0')}x`);
          }
        }
        break;
      }
      case 'open': {
        const specs = Array.from({ length: action.n }, () => {
          itemCounter += 1;
          const id = `itm_p${String(itemCounter).padStart(4, '0')}`;
          return action.number ? numberItem(id, '4') : choiceItem(id);
        });
        attempt(
          d.lesson.openItems(
            specs,
            {
              allowChange: action.allowChange,
              ...(action.timer ? { timerMs: 30_000 } : {}),
              ...(action.n > 1 ? { setId: `set_p${String(itemCounter).padStart(4, '0')}` } : {}),
            },
            now,
          ),
        );
        break;
      }
      case 'submit': {
        const ref = refAt(action.student);
        if (ref === undefined) break;
        const target = [...d.lesson.items.values()].at(-1);
        if (target === undefined) break;
        const previous = lastSubmission.get(ref);
        // 重发：学生端原样重发发件箱里的帧（submissionId、内容都不变）
        const resend = action.resend && previous !== undefined && previous.itemId === target.itemId;
        let body: AnswerSubmitBody;
        if (resend) {
          body = previous;
        } else {
          submissionCounter += 1;
          body = {
            itemId: target.itemId,
            submissionId: `3f2b6c1e-8d4a-4e2b-9c1d-${String(submissionCounter).padStart(12, '0')}`,
            answer:
              target.item.kind === 'number'
                ? { kind: 'number', text: action.option === 'b' ? '4' : '5' }
                : { kind: 'choice', option: action.option },
            elapsedMs: 100,
            createdOffline: action.offline,
          };
        }
        const before = d.events.length;
        const result = d.lesson.submit(ref, body, 1, now);
        for (const event of result.events) d.commit(event);
        // I5：原样重发不改状态
        if (resend) expect(d.events.length).toBe(before);
        lastSubmission.set(ref, body);
        break;
      }
      case 'close':
        attempt(d.lesson.closeItems(undefined, now));
        break;
      case 'reveal': {
        // 任何状态的题都试着揭晓：没收卷的必须被拒（I1）
        const item = [...d.lesson.items.values()].at(-1);
        if (item !== undefined)
          attempt(d.lesson.reveal(item.itemId, action.countLate ? { countLate: new Set(refs) } : {}, now));
        break;
      }
      case 'correct': {
        const revealed = [...d.lesson.items.values()].find(
          (item) => item.status === 'revealed' && item.item.kind === 'choice',
        );
        if (revealed !== undefined)
          attempt(
            d.lesson.correct(
              revealed.itemId,
              { kind: 'choice', option: 'a', answerLabel: 'A', keyStatus: 'teacher_confirmed' },
              undefined,
              new Map(),
              now,
            ),
          );
        break;
      }
      case 'void': {
        const item = [...d.lesson.items.values()].at(-1);
        if (item !== undefined) attempt(d.lesson.voidItem(item.itemId, 'wrong_item', now));
        break;
      }
      case 'buzzOpen':
        buzzCounter += 1;
        attempt(
          d.lesson.openBuzz(
            {
              buzzId: `buz_p${String(buzzCounter).padStart(4, '0')}`,
              armDelayMs: action.arm,
              windowMs: 10_000,
              excludeWinners: action.exclude,
            },
            now,
          ),
        );
        break;
      case 'buzzPress': {
        const ref = refAt(action.student);
        const buzz = d.lesson.activeBuzz();
        if (ref !== undefined && buzz !== undefined)
          for (const event of d.lesson.buzzPress(ref, buzz.buzzId, now).events) d.commit(event);
        break;
      }
      case 'buzzClose':
        attempt(d.lesson.closeBuzz('cancelled', now));
        break;
      case 'pick': {
        const ref = refAt(action.student);
        if (ref !== undefined) attempt(d.lesson.pick(ref, now));
        break;
      }
      case 'view': {
        const ref = refAt(action.student);
        if (ref !== undefined)
          attempt(d.lesson.startView(ref, `view_p${String(d.events.length).padStart(4, '0')}`, now));
        break;
      }
      case 'unview':
        attempt(d.lesson.stopView(now));
        break;
      case 'share': {
        const ref = refAt(action.student);
        if (ref !== undefined) attempt(d.lesson.startShare([ref], true, undefined, now));
        break;
      }
      case 'unshare':
        attempt(d.lesson.stopShare(now));
        break;
      case 'focus':
        attempt(d.lesson.setFocus(action.mode, undefined, now));
        break;
      case 'presence': {
        const ref = refAt(action.student);
        if (ref !== undefined)
          for (const event of d.lesson.presence(ref, action.active ? 'active' : 'background', 'item', now))
            d.commit(event);
        break;
      }
      case 'signal': {
        const ref = refAt(action.student);
        if (ref !== undefined) for (const event of d.lesson.signal(ref, 'hand', action.on, now)) d.commit(event);
        break;
      }
      case 'tick':
        d.tick(action.ms);
        break;
      case 'end':
        attempt(d.lesson.end(now));
        break;
    }
    for (const ref of refs)
      checkpoints.push({ ref, snapshot: snapshotFor(d.lesson, ref, d.streams.current(ref), d.now) });
  }
  return { d, refs, checkpoints };
}

describe('性质测试（F 第 6 节的不变量）', () => {
  it('随机操作序列', () => {
    fc.assert(
      fc.property(fc.array(actionArb, { maxLength: 70 }), (actions) => {
        const { d, refs, checkpoints } = runActions(actions);

        // I4：每个学生的 rev 从 1 起连续；任意时刻的快照 + 之后的事件 ≡ 最后的快照
        for (const ref of refs) {
          const frames = d.framesOf(ref);
          expect(frames.map((f) => f.rev)).toEqual(frames.map((_, i) => i + 1));
          const final = fromSnapshot(snapshotFor(d.lesson, ref, d.streams.current(ref), d.now));
          for (const checkpoint of checkpoints.filter((c) => c.ref === ref)) {
            const view = fromSnapshot(checkpoint.snapshot);
            for (const frame of frames.filter((f) => f.rev > checkpoint.snapshot.rev)) applyFrame(view, frame);
            expect(view).toEqual(final);
          }
        }

        // I1：揭晓之前一定收过卷；I6：下课后没有新事件；I9：题和抢答互斥；I8：每次抢答最多一个赢家，且不早于亮起
        const closed = new Set<string>();
        let ended = false;
        const openItems = new Set<string>();
        let activeBuzz: { buzzId: string; armAt: number } | undefined;
        const winners = new Map<string, number>();
        for (const event of d.events) {
          expect(ended, `下课后还有事件：${event.t}`).toBe(false);
          if (event.t === 'item.opened') {
            expect(activeBuzz).toBeUndefined();
            openItems.add(event.item.itemId);
          }
          if (event.t === 'item.closed' || event.t === 'item.voided') {
            closed.add(event.itemId);
            openItems.delete(event.itemId);
          }
          if (event.t === 'item.revealed') expect(closed.has(event.itemId)).toBe(true);
          if (event.t === 'buzz.opened') {
            expect(openItems.size).toBe(0);
            activeBuzz = { buzzId: event.buzzId, armAt: event.armAt };
          }
          if (event.t === 'buzz.closed') {
            if (event.winner !== undefined) {
              winners.set(event.buzzId, (winners.get(event.buzzId) ?? 0) + 1);
              expect(event.at).toBeGreaterThanOrEqual(activeBuzz!.armAt);
            }
            activeBuzz = undefined;
          }
          if (event.t === 'lesson.ended') ended = true;
        }
        for (const count of winners.values()) expect(count).toBe(1);

        // I3：不许改答案的题，每人最多一次 answer.accepted
        for (const item of d.lesson.items.values()) {
          if (item.allowChange) continue;
          const counts = new Map<string, number>();
          for (const event of d.events) {
            if (event.t === 'answer.accepted' && event.itemId === item.itemId)
              counts.set(event.ref, (counts.get(event.ref) ?? 0) + 1);
          }
          for (const count of counts.values()) expect(count).toBeLessThanOrEqual(1);
        }

        // 回放：同一串事件回放出同样的快照
        const replayed = Lesson.replay(d.events);
        for (const ref of refs) {
          expect(snapshotFor(replayed, ref, 0, d.now)).toEqual(snapshotFor(d.lesson, ref, 0, d.now));
        }
      }),
      { numRuns: 1000 },
    );
  });
});
