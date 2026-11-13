// 领域事件 → 发给每个学生的状态事件（带 rev 的那一类），以及某个学生的快照。
// 纯函数，只看事件生效之后的状态：回放日志时重新跑一遍，就能算回每个学生的 rev。
import type {
  HubEventFrame,
  ItemOpenedBody,
  ItemRevealedBody,
  Snapshot,
  SnapshotItem,
  SnapshotOpenItem,
} from '@aiclass/classroom-protocol';
import type { DomainEvent, StudentRef } from './events';
import type { ItemState, Lesson } from './lesson';

export type HubEventType = HubEventFrame['type'];
type BodyOf<T extends HubEventType> = Extract<HubEventFrame, { type: T }>['body'];

/** 发给一个学生的一条状态事件（rev 由调用方按学生分配）。 */
export type Outbound = {
  [T in HubEventType]: { readonly to: StudentRef; readonly type: T; readonly body: BodyOf<T> };
}[HubEventType];

export const iso = (ms: number): string => new Date(ms).toISOString();

export function itemOpenedBody(item: ItemState, now: number): ItemOpenedBody {
  return {
    item: item.item,
    allowChange: item.allowChange,
    ...(item.timerEndsAt === undefined ? {} : { timer: { remainingMs: Math.max(0, item.timerEndsAt - now) } }),
    ...(item.setId === undefined ? {} : { setId: item.setId }),
    ...(item.position === undefined ? {} : { position: item.position }),
  };
}

/** 揭晓：答案键 + 这个学生自己的结果，不带别人的（F 第 5 节）。 */
export function itemRevealedBody(item: ItemState, ref: StudentRef): ItemRevealedBody {
  const submission = item.submissions.get(ref);
  return {
    itemId: item.itemId,
    key: item.key,
    ...(item.solution === undefined ? {} : { solution: item.solution }),
    yours: {
      ...(submission === undefined ? {} : { submissionId: submission.submissionId, answer: submission.answer }),
      correct: item.verdicts?.get(ref) ?? null,
    },
    evidence: item.evidence ?? 'activity_only',
  };
}

function toAll<T extends HubEventType>(lesson: Lesson, type: T, body: BodyOf<T>): Outbound[] {
  return [...lesson.students.keys()].map((to) => ({ to, type, body }) as Outbound);
}

function toEach<T extends HubEventType>(
  refs: Iterable<StudentRef>,
  type: T,
  body: (ref: StudentRef) => BodyOf<T>,
): Outbound[] {
  return [...refs].map((to) => ({ to, type, body: body(to) }) as Outbound);
}

function requireItem(lesson: Lesson, itemId: string): ItemState {
  const item = lesson.items.get(itemId);
  if (item === undefined) throw new Error(`没有这道题：${itemId}`);
  return item;
}

export function project(lesson: Lesson, event: DomainEvent): Outbound[] {
  switch (event.t) {
    case 'lesson.started':
    case 'student.joined':
    case 'student.presence':
    case 'student.signal':
    case 'item.shown':
    case 'answer.accepted':
      return [];
    case 'focus.set':
      return toAll(lesson, 'focus.set', lesson.focus);
    case 'timer.set':
      return toAll(lesson, 'timer.set', {
        remainingMs: event.remainingMs,
        ...(event.label === undefined ? {} : { label: event.label }),
      });
    case 'item.opened':
      return toAll(lesson, 'item.opened', itemOpenedBody(requireItem(lesson, event.item.itemId), event.at));
    case 'item.closed':
      return toAll(lesson, 'item.closed', { itemId: event.itemId, closedAt: iso(event.at) });
    case 'item.revealed': {
      const item = requireItem(lesson, event.itemId);
      return toEach(lesson.students.keys(), 'item.revealed', (ref) => itemRevealedBody(item, ref));
    }
    case 'item.corrected': {
      const item = requireItem(lesson, event.itemId);
      return toEach(lesson.students.keys(), 'item.corrected', (ref) => itemRevealedBody(item, ref));
    }
    case 'item.voided':
      return toAll(lesson, 'item.voided', { itemId: event.itemId, reason: event.reason });
    case 'student.picked':
      return [{ to: event.ref, type: 'pick.you', body: {} }];
    case 'buzz.opened': {
      const eligible = new Set(event.eligible);
      return toEach(lesson.students.keys(), 'buzz.opened', (ref) => ({
        buzzId: event.buzzId,
        armInMs: event.armAt - event.at,
        eligible: eligible.has(ref),
      }));
    }
    case 'buzz.closed':
      return toEach(lesson.students.keys(), 'buzz.closed', (ref) => ({
        buzzId: event.buzzId,
        result: event.outcome === 'won' ? (ref === event.winner ? 'won' : 'lost') : event.outcome,
      }));
    case 'view.started':
      return [{ to: event.ref, type: 'view.started', body: { viewId: event.viewId } }];
    case 'view.stopped':
      return [{ to: event.ref, type: 'view.stopped', body: { viewId: event.viewId } }];
    case 'share.started':
      return toEach(event.refs, 'share.started', () => ({
        anonymous: event.anonymous,
        ...(event.itemId === undefined ? {} : { itemId: event.itemId }),
      }));
    case 'share.stopped':
      return toEach(event.refs, 'share.stopped', () => ({}));
    case 'scene.changed':
      return toAll(lesson, 'scene.changed', event.scene);
    case 'practice.suggested':
      return toEach(event.refs, 'practice.suggested', () => ({
        kp: event.kp,
        ...(event.skill === undefined ? {} : { skill: event.skill }),
        reason: 'class_weak' as const,
      }));
    case 'lesson.ended':
      return toAll(lesson, 'lesson.ended', { endedAt: iso(event.at) });
  }
}

/** 某个学生（重新）连上时的完整状态：学生端按它对账，不靠补发漏掉的事件（F 第 4 节）。 */
export function snapshotFor(lesson: Lesson, ref: StudentRef, rev: number, now: number): Snapshot {
  const items = [...lesson.items.values()];
  const timer = lesson.timer;
  const buzz = lesson.activeBuzz();
  const openItems = items
    .filter((item) => item.status === 'open')
    .map((item): SnapshotOpenItem => {
      const submission = item.submissions.get(ref);
      return {
        opened: itemOpenedBody(item, now),
        ...(submission === undefined
          ? {}
          : { yours: { submissionId: submission.submissionId, answer: submission.answer, correct: null } }),
      };
    });
  return {
    rev,
    lesson: { startedAt: iso(lesson.startedAt), ...(lesson.title === undefined ? {} : { title: lesson.title }) },
    focus: lesson.focus,
    ...(timer !== undefined && timer.endsAt !== null && timer.endsAt > now
      ? { timer: { remainingMs: timer.endsAt - now, ...(timer.label === undefined ? {} : { label: timer.label }) } }
      : {}),
    openItems,
    items: items.map((item): SnapshotItem => ({
      itemId: item.itemId,
      state: item.status,
      ...(item.status === 'revealed' ? { revealed: itemRevealedBody(item, ref) } : {}),
    })),
    beingViewed: [...lesson.views.values()].includes(ref),
    shared: lesson.share?.refs.includes(ref) ?? false,
    ...(lesson.scene === undefined ? {} : { scene: lesson.scene }),
    ...(buzz === undefined
      ? {}
      : {
          buzz: {
            buzzId: buzz.buzzId,
            armInMs: Math.min(5000, Math.max(0, buzz.armAt - now)),
            eligible: buzz.eligible.has(ref),
          },
        }),
  };
}

/** 按学生分配 rev：每个学生一条流，从 1 起连续（F 的 I4）。 */
export class Streams {
  private readonly revs = new Map<StudentRef, number>();

  current(ref: StudentRef): number {
    return this.revs.get(ref) ?? 0;
  }

  next(ref: StudentRef): number {
    const rev = this.current(ref) + 1;
    this.revs.set(ref, rev);
    return rev;
  }
}
