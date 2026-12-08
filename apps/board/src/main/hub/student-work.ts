import type { ViewFrameBody } from '@aiclass/classroom-protocol';
import type { ServerResponse } from 'node:http';
import type { StudentWorkFrame } from '../../shared/board-view';
import type { CommandResult } from '../../shared/commands';
import type { HubService } from './service';

const MAX_WORK_COORDINATES = 60_000;
const MAX_WORK_STROKES = 199;
const WORK_LEASE_MS = 8_000;
const WORK_POLL_MS = 2_000;

export class StudentWork {
  private readonly strokes = new Map<string, StudentWorkFrame['strokes'][number]>();
  private itemId: ViewFrameBody['itemId'];
  private viewId: ViewFrameBody['viewId'] | undefined;

  update(hub: HubService, ref: string, body: ViewFrameBody): StudentWorkFrame | undefined {
    const student = hub.lesson?.students.get(ref);
    if (!student) return;
    if (body.viewId !== this.viewId || body.itemId !== this.itemId) {
      this.strokes.clear();
      this.itemId = body.itemId;
      this.viewId = body.viewId;
    }
    for (const op of body.ink ?? []) {
      if (op.op === 'clear') this.strokes.clear();
      else if (op.op === 'remove') {
        for (const id of op.strokeIds) this.strokes.delete(id);
      } else if (
        op.points.length % 3 === 0 &&
        op.width <= 100 &&
        op.points.every((point) => Number.isFinite(point) && Math.abs(point) <= 100_000)
      ) {
        this.strokes.set(op.strokeId, { id: op.strokeId, color: op.color, width: op.width, points: op.points });
      }
    }
    let points = 0;
    let strokes = 0;
    for (const stroke of [...this.strokes.values()].reverse()) {
      points += stroke.points.length;
      strokes++;
      if (points > MAX_WORK_COORDINATES || strokes > MAX_WORK_STROKES) this.strokes.delete(stroke.id);
    }
    const answer = body.draft;
    const draft = (() => {
      switch (answer?.kind) {
        case 'choice':
          return answer.option.toUpperCase();
        case 'multi_choice':
          return answer.options.join('+').toUpperCase();
        case 'true_false':
          return answer.value ? '对' : '错';
        case 'number':
        case 'expression':
          return answer.text;
        default:
          return null;
      }
    })();
    return {
      ref,
      seat: student.seat,
      name: hub.classStore.nameOf(student.seat) ?? '',
      itemId: body.itemId ?? null,
      draft,
      strokes: [...this.strokes.values()],
      at: Date.now(),
    };
  }
}

type Reply = (status: number, value: unknown) => void;

export class StudentWorkFeed {
  private reading: { readonly ticket: string; readonly viewId: string; readonly work: StudentWork } | undefined;
  private latest: { readonly rev: number; readonly frame: StudentWorkFrame } | undefined;
  private pending: Reply | undefined;
  private expiry?: NodeJS.Timeout;

  start(hub: HubService, lessonId: string | null, ticket: string, ref: string): CommandResult {
    if (!lessonId || hub.lesson?.lessonId !== lessonId) return { ok: false, error: 'lesson_ended' };
    const result = hub.startView(ref);
    if (!result.ok) return result;
    this.clear();
    const viewId = hub.lesson.views.keys().next().value;
    if (viewId === undefined) return { ok: false, error: 'view_ended' };
    this.reading = { ticket, viewId, work: new StudentWork() };
    this.renew(hub, ticket);
    return result;
  }

  push(hub: HubService, ref: string, body: ViewFrameBody): void {
    if (this.reading?.viewId !== body.viewId) return;
    const frame = this.reading.work.update(hub, ref, body);
    if (!frame) return;
    this.latest = { rev: (this.latest?.rev ?? 0) + 1, frame };
    this.pending?.(200, this.latest);
  }

  poll(hub: HubService, ticket: string, after: number, response: ServerResponse, reply: Reply): void {
    if (this.reading?.ticket !== ticket || !this.isActive(hub)) {
      reply(410, { error: 'view_ended' });
      return;
    }
    this.renew(hub, ticket);
    if (this.latest && this.latest.rev > after) {
      reply(200, this.latest);
      return;
    }
    this.pending?.(204, undefined);
    const cleanup = () => {
      clearTimeout(timeout);
      response.off('close', cleanup);
      if (this.pending === finish) this.pending = undefined;
    };
    const finish: Reply = (status, value) => {
      cleanup();
      reply(status, value);
    };
    const timeout = setTimeout(() => finish(204, undefined), WORK_POLL_MS);
    this.pending = finish;
    response.once('close', cleanup);
  }

  stop(hub: HubService, ticket: string): void {
    if (this.reading?.ticket !== ticket) return;
    const active = this.isActive(hub);
    this.clear();
    if (active) hub.stopView();
  }

  sync(hub: HubService): void {
    if (this.reading && !this.isActive(hub)) this.clear();
  }

  clear(): void {
    clearTimeout(this.expiry);
    this.reading = undefined;
    this.latest = undefined;
    this.pending?.(410, { error: 'view_ended' });
  }

  private isActive(hub: HubService): boolean {
    return this.reading !== undefined && hub.lesson?.ended === false && hub.lesson.views.has(this.reading.viewId);
  }

  private renew(hub: HubService, ticket: string): void {
    clearTimeout(this.expiry);
    this.expiry = setTimeout(() => this.stop(hub, ticket), WORK_LEASE_MS);
    this.expiry.unref();
  }
}
