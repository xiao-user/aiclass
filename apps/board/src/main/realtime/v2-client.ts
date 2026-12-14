import { randomUUID } from 'node:crypto';
import { WebSocket } from 'ws';

export interface V2User {
  readonly id: string;
  readonly username: string;
  readonly displayName: string;
  readonly role: 'teacher' | 'student' | 'admin';
  readonly schoolId: string;
}

export interface V2AuthSession {
  readonly accessToken: string;
  readonly refreshToken: string;
  readonly expiresAt: number;
  readonly user: V2User;
  readonly classIds: readonly string[];
}

export interface V2ClassSummary {
  readonly id: string;
  readonly schoolId: string;
  readonly grade: string;
  readonly name: string;
  readonly teacherId: string;
  readonly memberCount?: number;
}

export interface V2RoomSummary {
  readonly id: string;
  readonly classId: string;
  readonly teacherId: string;
  readonly title: string;
  readonly joinCode: string;
  readonly status: 'live' | 'ended';
  readonly autoAdmit: boolean;
  readonly focusMode: 'free' | 'answering' | 'locked';
  readonly screenMode: 'none' | 'static' | 'trtc';
  readonly seq: number;
  readonly startedAt: number;
}

export interface V2PresignedUpload {
  readonly mode: 'cos' | 'local';
  readonly key: string;
  readonly uploadUrl: string;
  readonly uploadMethod: 'PUT';
  readonly uploadHeaders: Readonly<Record<string, string>>;
  readonly readUrl: string;
  readonly expiresAt: number;
}

export interface V2TrtcCredentials {
  readonly enabled: boolean;
  readonly sdkAppId?: number;
  readonly strRoomId?: string;
  readonly userId?: string;
  readonly userSig?: string;
  readonly role?: 'anchor' | 'audience';
  readonly expiresAt?: number;
  readonly reason?: string;
}

export type V2ConnectionState = 'disconnected' | 'connecting' | 'connected' | 'reconnecting';

export interface V2ClientListeners {
  readonly onSnapshot?: (snapshot: Record<string, unknown>, seq: number) => void;
  readonly onEvent?: (event: Record<string, unknown>, seq: number) => void;
  readonly onWorkFrame?: (frame: Record<string, unknown>) => void;
  readonly onState?: (state: V2ConnectionState) => void;
  readonly onSessionUpdated?: (session: V2AuthSession) => void;
}

export class RealtimeClassroomClient {
  private readonly origin: string;
  private session: V2AuthSession | undefined;
  private ws: WebSocket | undefined;
  private roomId: string | undefined;
  private lastSeq = 0;
  private state: V2ConnectionState = 'disconnected';
  private reconnectTimer: NodeJS.Timeout | undefined;
  private reconnectAttempt = 0;
  private closed = false;
  private readonly listeners: V2ClientListeners;
  private readonly pendingAcks = new Map<
    string,
    {
      resolve: (value: Record<string, unknown>) => void;
      reject: (reason: Error) => void;
      timer: NodeJS.Timeout;
    }
  >();

  constructor(origin: string, listeners: V2ClientListeners = {}, initialSession?: V2AuthSession) {
    this.origin = origin.replace(/\/+$/, '');
    this.listeners = listeners;
    this.session = initialSession;
  }

  get connectionState(): V2ConnectionState {
    return this.state;
  }

  get currentSession(): V2AuthSession | undefined {
    return this.session;
  }

  get activeRoomId(): string | undefined {
    return this.roomId;
  }

  async login(username: string, password: string): Promise<V2AuthSession> {
    const res = await this.httpJson('/v2/auth/login', 'POST', { username, password }, false);
    const next = this.toSession(res);
    this.session = next;
    this.listeners.onSessionUpdated?.(next);
    return next;
  }

  async requestDeviceCode(): Promise<{
    readonly deviceCode: string;
    readonly userCode: string;
    readonly expiresAt: number;
  }> {
    const res = await this.httpJson('/v2/auth/device-code', 'POST', {}, false);
    return {
      deviceCode: String(res['deviceCode']),
      userCode: String(res['userCode']),
      expiresAt: Number(res['expiresAt']),
    };
  }

  async pollDeviceCode(
    deviceCode: string,
  ): Promise<
    { readonly status: 'pending' | 'expired' } | { readonly status: 'approved'; readonly session: V2AuthSession }
  > {
    const res = await fetch(`${this.origin}/v2/auth/device-poll?deviceCode=${encodeURIComponent(deviceCode)}`, {
      signal: AbortSignal.timeout(12_000),
    });
    if (res.status === 404) return { status: 'expired' };
    const data = (await res.json()) as Record<string, unknown>;
    if (data['status'] === 'approved') {
      const next = this.toSession(data);
      this.session = next;
      this.listeners.onSessionUpdated?.(next);
      return { status: 'approved', session: next };
    }
    return { status: 'pending' };
  }

  async refreshIfNeeded(): Promise<string> {
    if (!this.session) throw new Error('not_authenticated');
    if (Date.now() < this.session.expiresAt - 60_000) return this.session.accessToken;
    const res = await this.httpJson('/v2/auth/refresh', 'POST', { refreshToken: this.session.refreshToken }, false);
    const next = this.toSession(res);
    this.session = next;
    this.listeners.onSessionUpdated?.(next);
    return next.accessToken;
  }

  async listClasses(): Promise<readonly V2ClassSummary[]> {
    const res = await this.httpJson('/v2/classes', 'GET');
    return (res['classes'] as V2ClassSummary[]) ?? [];
  }

  async createClass(name: string, grade = 'grade8'): Promise<V2ClassSummary> {
    const res = await this.httpJson('/v2/classes', 'POST', { name, grade });
    return res['class'] as V2ClassSummary;
  }

  async generateRoster(classId: string, count: number): Promise<void> {
    await this.httpJson(`/v2/classes/${encodeURIComponent(classId)}/members/generate`, 'POST', { count });
  }

  async importRosterMembers(
    classId: string,
    members: readonly { readonly seat: string; readonly displayName: string }[],
  ): Promise<void> {
    await this.httpJson(`/v2/classes/${encodeURIComponent(classId)}/members/import`, 'POST', { members });
  }

  async startRoom(classId: string, title: string, autoAdmit = true): Promise<V2RoomSummary> {
    const res = await this.httpJson('/v2/rooms', 'POST', { classId, title, autoAdmit });
    return res['room'] as V2RoomSummary;
  }

  async endRoom(roomId: string): Promise<void> {
    await this.httpJson(`/v2/rooms/${encodeURIComponent(roomId)}/end`, 'POST', {});
  }

  async uploadMedia(
    scope: 'figures' | 'submissions' | 'screen',
    bytes: Uint8Array,
    mime: 'image/png' | 'image/jpeg' | 'image/webp',
  ): Promise<string> {
    const presigned = (await this.httpJson('/v2/media/presign-upload', 'POST', {
      scope,
      mime,
    })) as unknown as V2PresignedUpload;
    const token = await this.refreshIfNeeded();
    const put = await fetch(presigned.uploadUrl, {
      method: presigned.uploadMethod,
      headers: {
        ...presigned.uploadHeaders,
        ...(presigned.mode === 'local' ? { authorization: `Bearer ${token}` } : {}),
      },
      body: Buffer.from(bytes),
      signal: AbortSignal.timeout(25_000),
    });
    if (!put.ok) throw new Error(`media_upload_failed:${put.status}`);
    return presigned.readUrl;
  }

  async requestTrtcToken(roomId: string): Promise<V2TrtcCredentials> {
    return (await this.httpJson(
      `/v2/rooms/${encodeURIComponent(roomId)}/rtc-token`,
      'POST',
      {},
    )) as unknown as V2TrtcCredentials;
  }

  async connectRoom(roomId: string): Promise<void> {
    this.closed = false;
    this.roomId = roomId;
    this.lastSeq = 0;
    this.reconnectAttempt = 0;
    await this.openSocket();
  }

  async sendCommand(
    type: string,
    payload: Record<string, unknown> = {},
    timeoutMs = 8000,
  ): Promise<Record<string, unknown>> {
    if (!this.ws || this.ws.readyState !== WebSocket.OPEN) {
      throw new Error('ws_not_connected');
    }
    const reqId = randomUUID();
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pendingAcks.delete(reqId);
        reject(new Error('command_timeout'));
      }, timeoutMs);
      this.pendingAcks.set(reqId, { resolve, reject, timer });
      this.ws!.send(JSON.stringify({ type, reqId, ...payload }));
    });
  }

  disconnect(): void {
    this.closed = true;
    if (this.reconnectTimer) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = undefined;
    }
    for (const [id, pending] of this.pendingAcks) {
      clearTimeout(pending.timer);
      pending.reject(new Error('disconnected'));
      this.pendingAcks.delete(id);
    }
    if (this.ws) {
      this.ws.close(1000, 'client_disconnect');
      this.ws = undefined;
    }
    this.setState('disconnected');
  }

  private async openSocket(): Promise<void> {
    if (this.closed || !this.roomId) return;
    const token = await this.refreshIfNeeded();
    if (this.ws) {
      this.ws.removeAllListeners();
      this.ws.close();
      this.ws = undefined;
    }
    this.setState(this.reconnectAttempt === 0 ? 'connecting' : 'reconnecting');
    const wsUrl = `${this.origin.replace(/^http/, 'ws')}/v2/ws`;
    const ws = new WebSocket(wsUrl);
    this.ws = ws;

    ws.on('open', () => {
      this.reconnectAttempt = 0;
      ws.send(
        JSON.stringify({
          type: 'auth',
          token,
          roomId: this.roomId,
          ...(this.lastSeq > 0 ? { afterSeq: this.lastSeq } : {}),
        }),
      );
      this.setState('connected');
    });

    ws.on('message', (raw) => {
      let frame: Record<string, unknown>;
      try {
        frame = JSON.parse((raw as Buffer).toString('utf8')) as Record<string, unknown>;
      } catch {
        return;
      }
      if (typeof frame['seq'] === 'number' && frame['seq'] > this.lastSeq) {
        this.lastSeq = frame['seq'];
      }
      const type = typeof frame['type'] === 'string' ? frame['type'] : '';
      if (type === 'ack' && typeof frame['reqId'] === 'string') {
        const entry = this.pendingAcks.get(frame['reqId']);
        if (entry) {
          clearTimeout(entry.timer);
          this.pendingAcks.delete(frame['reqId']);
          if (frame['ok'] === true) entry.resolve(frame);
          else entry.reject(new Error(typeof frame['error'] === 'string' ? frame['error'] : 'command_failed'));
        }
        return;
      }
      if (type === 'room.snapshot' && frame['snapshot'] && typeof frame['snapshot'] === 'object') {
        this.listeners.onSnapshot?.(frame['snapshot'] as Record<string, unknown>, this.lastSeq);
        return;
      }
      if (type === 'room.delta' && Array.isArray(frame['events'])) {
        for (const ev of frame['events'] as Record<string, unknown>[]) {
          this.listeners.onEvent?.(ev, Number(ev['seq'] ?? this.lastSeq));
        }
        return;
      }
      if (type === 'room.event' && frame['event'] && typeof frame['event'] === 'object') {
        this.listeners.onEvent?.(frame['event'] as Record<string, unknown>, this.lastSeq);
        return;
      }
      if (type === 'work.frame') {
        this.listeners.onWorkFrame?.(frame);
      }
    });

    ws.on('close', () => {
      if (this.closed) return;
      this.scheduleReconnect();
    });

    ws.on('error', () => undefined);
  }

  private scheduleReconnect(): void {
    if (this.closed || this.reconnectTimer) return;
    this.setState('reconnecting');
    const delay = Math.min(10_000, 500 * 2 ** Math.min(this.reconnectAttempt, 5));
    this.reconnectAttempt += 1;
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = undefined;
      void this.openSocket().catch(() => this.scheduleReconnect());
    }, delay);
    this.reconnectTimer.unref();
  }

  private setState(next: V2ConnectionState): void {
    if (this.state === next) return;
    this.state = next;
    this.listeners.onState?.(next);
  }

  private async httpJson(
    path: string,
    method: 'GET' | 'POST' | 'PUT' | 'DELETE',
    body?: unknown,
    auth = true,
  ): Promise<Record<string, unknown>> {
    const token = auth ? await this.refreshIfNeeded() : undefined;
    const res = await fetch(`${this.origin}${path}`, {
      method,
      headers: {
        ...(body !== undefined ? { 'content-type': 'application/json' } : {}),
        ...(token ? { authorization: `Bearer ${token}` } : {}),
      },
      ...(body !== undefined ? { body: JSON.stringify(body) } : {}),
      signal: AbortSignal.timeout(15_000),
    });
    const data = (await res.json()) as Record<string, unknown>;
    if (!res.ok) {
      throw new Error(typeof data['error'] === 'string' ? data['error'] : `http_${res.status}`);
    }
    return data;
  }

  private toSession(res: Record<string, unknown>): V2AuthSession {
    const expiresIn = Number(res['expiresIn'] ?? 900);
    return {
      accessToken: String(res['accessToken']),
      refreshToken: String(res['refreshToken']),
      expiresAt: Date.now() + expiresIn * 1000,
      user: res['user'] as V2User,
      classIds: Array.isArray(res['classIds']) ? (res['classIds'] as string[]) : [],
    };
  }
}
