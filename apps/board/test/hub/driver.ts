// 测试用：驱动一节课的状态机，把每个事件投影成发给学生的帧（分配 rev），并对每一帧做严格的 schema 自检。
import type { AnswerKey, HubEventFrame, ItemPublic } from '@aiclass/classroom-protocol';
import { expect } from 'vitest';
import type { DomainEvent } from '../../src/main/hub/core/events';
import { seededRandom, ulid } from '../../src/main/hub/core/ids';
import { Lesson, type Decision } from '../../src/main/hub/core/lesson';
import { Streams, iso, project } from '../../src/main/hub/core/projection';
import { ProtocolValidator } from '../../src/main/hub/protocol-validator';

export const validator = new ProtocolValidator();

export class Driver {
  readonly lesson: Lesson;
  readonly events: DomainEvent[] = [];
  readonly streams = new Streams();
  readonly frames = new Map<string, HubEventFrame[]>();
  now = 1_731_300_000_000;
  private readonly random = seededRandom(7);

  constructor() {
    const { lesson, event } = Lesson.start({ lessonId: 'les_test0000000001', joinToken: 'T'.repeat(24) }, this.now);
    this.lesson = lesson;
    this.events.push(event);
  }

  tick(ms: number): this {
    this.now += ms;
    return this;
  }

  run(decision: Decision): readonly DomainEvent[] {
    if (!decision.ok) throw new Error(`decision failed: ${decision.error}`);
    for (const event of decision.events) this.commit(event);
    return decision.events;
  }

  commit(event: DomainEvent): void {
    this.events.push(event);
    this.lesson.apply(event);
    for (const out of project(this.lesson, event)) {
      const frame = {
        v: 1,
        type: out.type,
        id: ulid(this.now, this.random),
        lessonId: this.lesson.lessonId,
        rev: this.streams.next(out.to),
        sentAt: iso(this.now),
        body: out.body,
      } as HubEventFrame;
      expect(validator.checkHubFrame(frame), `${frame.type} → ${out.to}`).toBeUndefined();
      const list = this.frames.get(out.to) ?? [];
      list.push(frame);
      this.frames.set(out.to, list);
    }
  }

  join(seat: string): string {
    const ref = `stu_seat${seat.padStart(3, '0')}x`;
    this.run(
      this.lesson.join(
        { ref, seat, installId: `install-${seat}`, platform: 'ios', appVersion: '1.0.0', focus: 'none' },
        this.now,
      ),
    );
    return ref;
  }

  framesOf(ref: string): HubEventFrame[] {
    return this.frames.get(ref) ?? [];
  }
}

export function choiceItem(itemId: string): { item: ItemPublic; key: AnswerKey } {
  return {
    item: {
      itemId,
      kind: 'choice',
      source: 'bank',
      problem: {
        id: 'cmm-718',
        type: 'choice',
        stem: '若 CD = 8，则 CE 的长是（　　）',
        options: [
          { key: 'a', text: '2' },
          { key: 'b', text: '4' },
          { key: 'c', text: '6' },
        ],
        figures: [],
      },
      kp: ['m9a-circle'],
      difficulty: 1,
      aiGenerated: false,
    },
    key: { kind: 'choice', option: 'b', answerLabel: 'B. 4', keyStatus: 'corroborated' },
  };
}

export function numberItem(itemId: string, key: string, keyStatus: AnswerKey['keyStatus'] = 'verified') {
  return {
    item: {
      itemId,
      kind: 'number',
      source: 'teacher',
      problem: { id: 'live-1', type: 'fill', stem: '1/2 + 1/3 = ?', options: [], figures: [] },
      kp: [],
      difficulty: 1,
      aiGenerated: false,
    } satisfies ItemPublic,
    key: { kind: 'number', text: key, answerLabel: key, keyStatus } satisfies AnswerKey,
  };
}
