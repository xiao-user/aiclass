import { randomUUID } from 'node:crypto';
import { setTimeout as sleep } from 'node:timers/promises';
import type { ScreenFrame } from '../board/screen-projection';
import type { BoardView, LessonReport, StudentWorkFrame } from '../../shared/board-view';
import type { BoardCommand, CommandResult } from '../../shared/commands';
import type { PreparedFolder } from '../../shared/prepared';
import { SerialQueue } from '../serial-queue';
import { MAX_TEACHER_FIGURE_BYTES } from './cloud';
import type { FileStore } from './store/file-store';
import type { Roster } from './store/roster';

const EMPTY_VIEW: BoardView = {
  gateway: null,
  hub: { port: 0, addresses: [], fingerprint: '' },
  roster: { className: '', students: [] },
  resumable: false,
  lesson: null,
  lastCapture: null,
  now: 0,
};

interface WorkRequest {
  readonly ticket: string;
  readonly ref: string;
  readonly abort: AbortController;
  readonly frame: (value: StudentWorkFrame | null) => void;
}

interface ScreenShare {
  readonly lessonId: string;
  readonly ticket: string;
  readonly signal: AbortSignal;
  readonly start: Promise<CommandResult>;
  lastImage: Buffer | undefined;
  nextImageAt: number;
  lastContactAt: number;
}

export class CloudClassroomClient {
  private readonly queue = new SerialQueue();
  private snapshot = EMPTY_VIEW;
  private connection: NonNullable<BoardView['classroomConnection']> = 'connecting';
  private poll: Promise<void> | undefined;
  private readonly endpoint: URL;
  private readonly token: string;
  private prepared: PreparedFolder | undefined;
  private captured: PreparedFolder | undefined;
  private captureFolderId: string | undefined;
  private migrationVersion: number | undefined;
  private work: WorkRequest | undefined;
  private screen: ScreenShare | undefined;
  private readonly uploadedFigures = new Set<string>();
  private sseConnected = false;

  constructor(origin: string, token: string) {
    const url = new URL(origin);
    if (url.protocol !== 'https:' || url.href !== `${url.origin}/` || !/^[A-Za-z0-9_-]{32,128}$/.test(token))
      throw new Error('云课堂需要有效的 HTTPS 地址和教师凭据');
    this.endpoint = new URL('/classroom/v1/teacher', url);
    this.token = token;
  }

  view(): BoardView {
    return {
      ...this.snapshot,
      ...(this.prepared ? { prepared: this.prepared } : {}),
      classroomConnection: this.connection,
    };
  }

  captureFolder(id: string | undefined): void {
    this.captureFolderId = id;
    if (this.captured?.id !== id) this.captured = undefined;
  }

  preparedForCapture(): PreparedFolder | undefined {
    return this.prepared?.id === this.captureFolderId ? this.prepared : this.captured;
  }

  get streaming(): boolean {
    return this.sseConnected;
  }

  subscribe(onUpdate: () => void): () => void {
    const abort = new AbortController();
    let active = true;
    const loop = async () => {
      let backoffMs = 1_000;
      while (active && !abort.signal.aborted) {
        try {
          const url = new URL(this.endpoint);
          url.search = 'events';
          const response = await fetch(url, {
            method: 'GET',
            headers: {
              authorization: `Bearer ${this.token}`,
              accept: 'text/event-stream',
            },
            redirect: 'error',
            signal: abort.signal,
          });
          if (response.status === 401) {
            this.connection = 'unauthorized';
            await response.body?.cancel();
            backoffMs = 15_000;
          } else if (
            !response.ok ||
            !response.body ||
            !(response.headers.get('content-type') ?? '').toLowerCase().startsWith('text/event-stream')
          ) {
            await response.body?.cancel();
            this.sseConnected = false;
            backoffMs = 30_000;
          } else {
            this.sseConnected = true;
            backoffMs = 1_000;
            const reader = response.body.getReader() as ReadableStreamDefaultReader<Uint8Array>;
            const decoder = new TextDecoder();
            let buffer = '';
            while (active && !abort.signal.aborted) {
              const chunk = await reader.read();
              if (chunk.done) break;
              buffer += decoder.decode(chunk.value, { stream: true });
              let boundary = buffer.indexOf('\n\n');
              while (boundary !== -1) {
                const event = buffer.slice(0, boundary);
                buffer = buffer.slice(boundary + 2);
                if (event.includes('data:')) onUpdate();
                boundary = buffer.indexOf('\n\n');
              }
            }
            this.sseConnected = false;
          }
        } catch {
          this.sseConnected = false;
        }
        if (!active || abort.signal.aborted) break;
        try {
          await sleep(backoffMs, undefined, { signal: abort.signal });
        } catch {
          break;
        }
        backoffMs = Math.min(10_000, backoffMs * 2);
      }
      this.sseConnected = false;
    };
    void loop();
    return () => {
      active = false;
      this.sseConnected = false;
      abort.abort();
    };
  }

  refresh(): Promise<void> {
    this.poll ??= this.queue
      .run(() => this.readView())
      .finally(() => {
        this.poll = undefined;
      });
    return this.poll;
  }

  async report(): Promise<LessonReport | null> {
    return (await (await this.request('?report')).json()) as LessonReport | null;
  }

  async publishScreen(frame: ScreenFrame, lessonId: string, signal: AbortSignal): Promise<CommandResult> {
    try {
      signal.throwIfAborted();
      if (this.screen?.signal !== signal) {
        await this.stopScreen();
        signal.throwIfAborted();
        const ticket = randomUUID();
        const query = new URLSearchParams({ screen: ticket, lesson: lessonId });
        this.screen = {
          lessonId,
          ticket,
          signal,
          start: this.screenRequest(query, 'POST', { signal }),
          lastImage: undefined,
          nextImageAt: 0,
          lastContactAt: 0,
        };
      }
      const screen = this.screen;
      const started = await screen.start;
      if (!started.ok) return started;
      signal.throwIfAborted();
      const now = Date.now();
      const image = Buffer.from(frame.bytes.buffer, frame.bytes.byteOffset, frame.bytes.byteLength);
      const show = now >= screen.nextImageAt && !screen.lastImage?.equals(image);
      if (!show && now - screen.lastContactAt < 3000) return { ok: true };
      const query = new URLSearchParams({
        screen: screen.ticket,
        lesson: lessonId,
        width: String(frame.width),
        height: String(frame.height),
      });
      const response = await this.screenRequest(query, 'PUT', { signal, ...(show ? { body: image } : {}) });
      if (!response.ok) return response;
      screen.lastContactAt = Date.now();
      screen.nextImageAt = screen.lastContactAt + (response.retryAfterMs ?? 0);
      if (show && response.shown) screen.lastImage = image;
      return { ok: true };
    } catch {
      return { ok: false, error: '云端投屏连接已中断，请重试' };
    }
  }

  async stopScreen(allowRemote = false): Promise<CommandResult> {
    const screen = this.screen;
    this.screen = undefined;
    const lessonId = screen?.lessonId ?? (allowRemote ? this.snapshot.lesson?.lessonId : undefined);
    if (!lessonId) return { ok: true };
    try {
      if (screen) await screen.start.catch(() => {});
      const query = new URLSearchParams({ screen: screen?.ticket ?? 'current', lesson: lessonId });
      const result = await this.screenRequest(query, 'DELETE');
      if (!result.ok && (result.error === 'lesson_ended' || result.error === 'projection_ended')) return { ok: true };
      return result;
    } catch {
      return { ok: false, error: '连接已中断，云端会自动停止投屏' };
    }
  }

  private async screenRequest(
    query: URLSearchParams,
    method: 'POST' | 'PUT' | 'DELETE',
    options?: { signal?: AbortSignal; body?: Buffer },
  ): Promise<CommandResult & { shown?: boolean; retryAfterMs?: number }> {
    const response = await this.request(query.toString(), { ...options, method, allow: 409, timeoutMs: 5000 });
    const result = (await response.json()) as CommandResult & { shown?: boolean; retryAfterMs?: number };
    if (result.ok === true || (result.ok === false && typeof result.error === 'string')) return result;
    throw new Error('无效的投屏响应');
  }

  startWork(ref: string, frame: WorkRequest['frame']): Promise<CommandResult> {
    const lessonId = this.snapshot.lesson?.lessonId;
    if (!lessonId || this.snapshot.lesson?.ended) return Promise.resolve({ ok: false, error: 'no_lesson' });
    void this.stopWork();
    const work = { ticket: randomUUID(), ref, abort: new AbortController(), frame };
    this.work = work;
    return this.queue.run(async () => {
      if (this.work !== work) return { ok: true };
      try {
        const result = await this.send(
          { c: 'view.start', ref },
          `work=${work.ticket}&lesson=${encodeURIComponent(lessonId)}`,
        );
        if (result.ok && this.work === work) void this.readWork(work);
        else if (!result.ok && this.work === work) this.work = undefined;
        return result;
      } catch {
        if (this.work === work) this.work = undefined;
        return { ok: false, error: '无法开始查看学生作答，请重试' };
      }
    });
  }

  stopWork(): Promise<CommandResult> {
    const work = this.work;
    this.work = undefined;
    if (!work) return Promise.resolve({ ok: true });
    work.abort.abort();
    return this.queue.run(async () => {
      try {
        return await this.send({ c: 'view.stop' }, `work=${work.ticket}`);
      } catch {
        return { ok: false, error: '连接已中断，云端会自动停止查看' };
      }
    });
  }

  private async readWork(work: WorkRequest): Promise<void> {
    let after = 0;
    let failures = 0;
    while (this.work === work) {
      try {
        const response = await this.request(`work=${work.ticket}&after=${after}`, {
          allow: 410,
          signal: work.abort.signal,
        });
        if (response.status === 410) {
          await response.body?.cancel();
          break;
        }
        if (response.status === 204) {
          failures = 0;
          continue;
        }
        const { rev, frame } = (await response.json()) as { rev?: number; frame?: StudentWorkFrame };
        if (rev === undefined || !Number.isSafeInteger(rev) || rev <= after || frame?.ref !== work.ref)
          throw new Error('无效的学生作答');
        after = rev;
        failures = 0;
        if (this.work === work) work.frame(frame);
      } catch {
        if (this.work !== work || ++failures >= 3 || this.connection === 'unauthorized') break;
        await sleep(500, undefined, { signal: work.abort.signal }).catch(() => {});
      }
    }
    if (this.work === work) {
      void this.stopWork();
      work.frame(null);
    }
  }

  async importRoster(roster: Roster): Promise<void> {
    const result = await this.send(
      { ...roster, students: roster.students.map(({ seat, name }) => ({ seat, name })) },
      'import=roster',
    );
    if (!result.ok) throw new Error(result.error);
  }

  verifyLocalImport(): void {
    if (this.migrationVersion !== 1) throw new Error('云课堂尚未支持保留已有资料的导入');
  }

  async importPrepared(folder: PreparedFolder, files: FileStore): Promise<void> {
    await this.uploadFigures(
      folder.drafts.flatMap((draft) => draft.figureUrls),
      files,
      true,
    );
    const result = await this.send(folder, 'import=prepared');
    if (!result.ok) throw new Error(result.error);
  }

  private async uploadFigures(urls: readonly string[], files: FileStore, required = false): Promise<void> {
    const pending = [...new Set(urls)].filter((url) => !this.uploadedFigures.has(url));
    const concurrency = 4;
    for (let offset = 0; offset < pending.length; offset += concurrency) {
      await Promise.all(
        pending.slice(offset, offset + concurrency).map(async (url) => {
          const file = await files.getAsync(url);
          if (!file) {
            if (required) throw new Error('本机题图已丢失');
            return;
          }
          if (file.bytes.length > MAX_TEACHER_FIGURE_BYTES) throw new Error('题图超过 32 MB');
          const response = await this.request('', { method: 'PUT', body: file.bytes });
          const uploaded = (await response.json()) as { url?: string };
          if (uploaded.url !== url) throw new Error('云端题图校验失败，请重新添加图片');
          this.uploadedFigures.add(url);
        }),
      );
    }
  }

  async figure(url: string): Promise<{ bytes: Buffer; mime: string } | undefined> {
    if (!/^\/files\/[a-f0-9]{64}\.(png|jpg|webp)$/.test(url)) return undefined;
    const response = await this.request(`?figure=${encodeURIComponent(url)}`, { allow: 404 });
    if (response.status === 404) return undefined;
    const mime = response.headers.get('content-type');
    if (!mime || !/^image\/(png|jpeg|webp)$/.test(mime)) return undefined;
    const bytes = Buffer.from(await response.arrayBuffer());
    return bytes.length <= MAX_TEACHER_FIGURE_BYTES ? { bytes, mime } : undefined;
  }

  execute(command: BoardCommand, files: FileStore): Promise<CommandResult> {
    return this.queue.run(async () => {
      try {
        if (command.c === 'items.open' || command.c === 'prepared.save') {
          const drafts = command.c === 'items.open' ? command.drafts : command.value.drafts;
          const urls = drafts.flatMap((draft) => draft.figureUrls);
          await this.uploadFigures(urls, files);
          const sent = await this.send(command);
          if (!sent.ok && sent.error === 'figure_unavailable') {
            for (const url of urls) this.uploadedFigures.delete(url);
            await this.uploadFigures(urls, files);
            return await this.send(command);
          }
          return sent;
        }
        return await this.send(command);
      } catch {
        return {
          ok: false,
          error:
            this.connection === 'unauthorized' ? '云课堂教师凭据无效' : '无法确认云课堂操作结果，请查看当前状态后重试',
        };
      } finally {
        await this.readView();
      }
    });
  }

  private async send(command: BoardCommand | PreparedFolder | Roster, query = ''): Promise<CommandResult> {
    const response = await this.request(query, { method: 'POST', body: JSON.stringify(command), allow: 409 });
    const result = (await response.json()) as CommandResult;
    if (result.ok === true || (result.ok === false && typeof result.error === 'string')) return result;
    throw new Error('无效的云课堂操作结果');
  }

  private async readView(): Promise<void> {
    try {
      const params = new URLSearchParams({ view: '' });
      if (this.prepared) params.set('preparedRevision', `${this.prepared.id}:${this.prepared.revision}`);
      if (this.captureFolderId) params.set('captureFolder', this.captureFolderId);
      if (this.captured) params.set('captureRevision', String(this.captured.revision));
      const response = await this.request(params.toString());
      const { view, prepared, capturePrepared, migrationVersion } = (await response.json()) as {
        view?: BoardView;
        prepared?: PreparedFolder;
        capturePrepared?: PreparedFolder;
        migrationVersion?: number;
      };
      if (!view || typeof view.now !== 'number' || !Array.isArray(view.roster?.students) || view.lesson === undefined)
        throw new Error('无效的云课堂状态');
      const active = prepared ?? this.prepared;
      if (!active || !view.preparation || active.id !== view.preparation.activeId) throw new Error('无效的云端题组');
      const capture = capturePrepared ?? (this.prepared?.id === this.captureFolderId ? this.prepared : this.captured);
      const captureEntry = view.preparation.folders.find((folder) => folder.id === this.captureFolderId);
      this.captured =
        capture && captureEntry?.id === capture.id && captureEntry.revision === capture.revision ? capture : undefined;
      this.prepared = active;
      this.migrationVersion = migrationVersion;
      this.snapshot = view;
      this.connection = 'connected';
    } catch {
      if (this.connection !== 'unauthorized') this.connection = 'offline';
    }
  }

  private async request(
    query: string,
    options: { method?: string; body?: Buffer | string; allow?: number; signal?: AbortSignal; timeoutMs?: number } = {},
  ): Promise<Response> {
    const url = new URL(this.endpoint);
    url.search = query;
    const timeout = AbortSignal.timeout(options.timeoutMs ?? (options.method === 'PUT' ? 30_000 : 5_000));
    const response = await fetch(url, {
      method: options.method ?? 'GET',
      headers: {
        authorization: `Bearer ${this.token}`,
        ...(options.body === undefined
          ? {}
          : { 'content-type': typeof options.body === 'string' ? 'application/json' : 'application/octet-stream' }),
      },
      ...(options.body === undefined
        ? {}
        : { body: typeof options.body === 'string' ? options.body : new Uint8Array(options.body) }),
      redirect: 'error',
      signal: options.signal === undefined ? timeout : AbortSignal.any([timeout, options.signal]),
    });
    if (response.status === 401) this.connection = 'unauthorized';
    if (!response.ok && response.status !== options.allow) {
      await response.body?.cancel();
      throw new Error('云课堂请求失败');
    }
    return response;
  }
}
