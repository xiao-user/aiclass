import { randomBytes } from 'node:crypto';
import type { IncomingMessage } from 'node:http';
import type { CommandResult } from '../../shared/commands';
import { readBody, type FileResult } from './net/server';
import type { HubService } from './service';
import { sniffImage } from './store/file-store';

export const MAX_PROJECTION_BYTES = 192 * 1024;
const SCREEN_EGRESS_BYTES_PER_SECOND = 250 * 1024;
const SCREEN_LEASE_MS = 12_000;

type Reply = CommandResult | { readonly ok: true; readonly retryAfterMs: number; readonly shown: boolean };

export class CloudScreen {
  private share: { readonly lessonId: string; readonly ticket: string } | undefined;
  private frame: { readonly url: string; readonly bytes: Buffer } | undefined;
  private expiry: NodeJS.Timeout | undefined;
  private nextFrameAt = 0;

  file(url: string): FileResult | undefined {
    return this.frame?.url === url
      ? { bytes: this.frame.bytes, mime: 'image/jpeg', cacheControl: 'no-store' }
      : undefined;
  }

  async handle(hub: HubService, request: IncomingMessage, query: URLSearchParams): Promise<Reply> {
    const ticket = query.get('screen') ?? '';
    const lessonId = query.get('lesson');
    if (hub.lesson?.ended !== false || hub.lesson.lessonId !== lessonId) return { ok: false, error: 'lesson_ended' };
    if (request.method === 'DELETE' && ticket === 'current') {
      this.stop(hub);
      return { ok: true };
    }
    if (!/^[a-f0-9-]{36}$/.test(ticket)) return { ok: false, error: 'bad_projection' };
    if (request.method === 'POST') {
      if (this.share && this.share.ticket !== ticket) return { ok: false, error: 'projection_running' };
      this.share ??= { lessonId, ticket };
      this.renew(hub);
      return { ok: true };
    }
    const active = this.share;
    if (active?.ticket !== ticket || active.lessonId !== lessonId) return { ok: false, error: 'projection_ended' };
    if (request.method === 'DELETE') {
      this.stop(hub);
      return { ok: true };
    }
    if (request.method !== 'PUT') return { ok: false, error: 'bad_projection' };
    const frame = await readBody(request, MAX_PROJECTION_BYTES);
    if (this.share !== active || hub.lesson?.ended !== false || hub.lesson.lessonId !== lessonId)
      return { ok: false, error: 'projection_ended' };
    if (frame === 'too_large') return { ok: false, error: 'bad_image' };
    this.renew(hub);
    const now = Date.now();
    if (!frame.length || now < this.nextFrameAt)
      return { ok: true, shown: false, retryAfterMs: Math.max(0, this.nextFrameAt - now) };
    const width = Number(query.get('width'));
    const height = Number(query.get('height'));
    if (
      sniffImage(frame) !== 'jpg' ||
      ![width, height].every((size) => Number.isInteger(size) && size > 0 && size <= 1920)
    )
      return { ok: false, error: 'bad_image' };
    if (this.frame?.bytes.equals(frame)) return { ok: true, shown: true, retryAfterMs: 0 };
    const url = `/files/${randomBytes(32).toString('hex')}.jpg`;
    let viewers = 0;
    for (const ref of hub.lesson.students.keys()) if (hub.isConnected(ref)) viewers++;
    const retryAfterMs = Math.max(
      1000,
      Math.ceil((frame.length * Math.max(1, viewers) * 1000) / SCREEN_EGRESS_BYTES_PER_SECOND),
    );
    this.frame = { url, bytes: frame };
    this.nextFrameAt = now + retryAfterMs;
    const applied = hub.projectScreen({ kind: 'image', follow: true, width, height, image: { url } });
    return applied.ok ? { ok: true, shown: true, retryAfterMs } : applied;
  }

  sync(hub: HubService): void {
    if (this.share && (hub.lesson?.ended !== false || hub.lesson.lessonId !== this.share.lessonId)) this.clear();
  }

  clear(): void {
    clearTimeout(this.expiry);
    this.share = undefined;
    this.frame = undefined;
    this.nextFrameAt = 0;
  }

  private stop(hub: HubService): void {
    const hadFrame = this.frame !== undefined;
    this.clear();
    if (hadFrame && hub.lesson?.ended === false)
      hub.projectScreen({ kind: 'blank', follow: false, width: 1, height: 1 });
  }

  private renew(hub: HubService): void {
    clearTimeout(this.expiry);
    this.expiry = setTimeout(() => this.stop(hub), SCREEN_LEASE_MS);
    this.expiry.unref();
  }
}
