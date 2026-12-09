import { randomInt, randomUUID } from 'node:crypto';
import type { WebSocket } from 'ws';
import type { ClassroomRepository } from '../db/repository.js';
import { answerDisplayLabel, judgeObjective } from '../domain/judge.js';
import type {
  AnswerKey,
  BuzzState,
  FocusMode,
  ItemKind,
  JwtClaims,
  PendingAdmission,
  PracticeModule,
  RoomItemRecord,
  RoomItemView,
  RoomRecord,
  RoomSnapshot,
  StudentAnswer,
  StudentLivePresence,
  SubmissionRecord,
  WsClientFrame,
  WsServerFrame,
} from '../domain/types.js';

interface SocketSession {
  readonly ws: WebSocket;
  readonly claims: JwtClaims;
  readonly roomId: string;
  seat: string;
  displayName: string;
  hand: boolean;
  stuck: boolean;
  presence: 'active' | 'background';
  lastSeen: number;
  admitted: boolean;
}

interface RoomRuntime {
  room: RoomRecord;
  className: string;
  readonly teachers: Set<SocketSession>;
  readonly students: Map<string, SocketSession>;
  readonly joinedStudentIds: Set<string>;
  readonly guestSeats: Map<string, { seat: string; displayName: string }>;
  readonly pending: Map<string, { session: SocketSession; requestedAt: number }>;
  buzz: BuzzState | null;
  buzzTimer: NodeJS.Timeout | undefined;
  lastPick: RoomSnapshot['lastPick'];
  viewingStudentId: string | null;
}

export class RealtimeClassroomHub {
  private readonly repo: ClassroomRepository;
  private readonly rooms = new Map<string, RoomRuntime>();
  private readonly heartbeat: NodeJS.Timeout;

  constructor(repo: ClassroomRepository) {
    this.repo = repo;
    this.heartbeat = setInterval(() => {
      const now = Date.now();
      for (const runtime of this.rooms.values()) {
        const all = [...runtime.teachers, ...runtime.students.values()];
        for (const s of all) {
          if (now - s.lastSeen > 35_000) {
            s.ws.terminate();
          } else if (s.ws.readyState === s.ws.OPEN) {
            s.ws.ping();
          }
        }
      }
    }, 15_000);
    this.heartbeat.unref();
  }

  get liveRoomCount(): number {
    let count = 0;
    for (const r of this.rooms.values()) {
      if (r.room.status === 'live') count += 1;
    }
    return count;
  }

  close(): void {
    clearInterval(this.heartbeat);
    for (const runtime of this.rooms.values()) {
      if (runtime.buzzTimer) clearTimeout(runtime.buzzTimer);
      for (const s of [...runtime.teachers, ...runtime.students.values()]) {
        s.ws.close(1001, 'server_closing');
      }
    }
    this.rooms.clear();
  }

  async createLiveRoom(options: {
    readonly classId: string;
    readonly teacherId: string;
    readonly title: string;
    readonly autoAdmit?: boolean;
  }): Promise<RoomRecord> {
    const cls = await this.repo.getClassById(options.classId);
    if (!cls) throw new Error('class_not_found');
    if (cls.teacherId !== options.teacherId) throw new Error('forbidden');

    let joinCode = '';
    for (let attempt = 0; attempt < 20; attempt += 1) {
      const candidate = String(randomInt(100000, 1000000));
      const existing = await this.repo.findLiveRoomByCode(candidate);
      if (!existing) {
        joinCode = candidate;
        break;
      }
    }
    if (!joinCode) throw new Error('code_exhausted');

    const now = Date.now();
    const room: RoomRecord = {
      id: `rm_${randomUUID().replace(/-/g, '').slice(0, 16)}`,
      classId: cls.id,
      teacherId: options.teacherId,
      title: options.title.trim() || `${cls.name} 课堂`,
      joinCode,
      status: 'live',
      autoAdmit: options.autoAdmit ?? true,
      focusMode: 'free',
      focusMessage: null,
      timerEndsAt: null,
      timerLabel: null,
      screenFrameUrl: null,
      screenMode: 'none',
      seq: 1,
      startedAt: now,
      endedAt: null,
    };
    await this.repo.createRoom(room);
    await this.ensureRuntime(room.id);
    return room;
  }

  async endRoom(roomId: string, teacherId: string): Promise<RoomRecord> {
    const runtime = await this.ensureRuntime(roomId);
    if (!runtime) throw new Error('room_not_found');
    if (runtime.room.teacherId !== teacherId) throw new Error('forbidden');
    if (runtime.room.status === 'ended') return runtime.room;

    const now = Date.now();
    runtime.room = {
      ...runtime.room,
      status: 'ended',
      endedAt: now,
      seq: runtime.room.seq + 1,
    };
    await this.repo.updateRoom(runtime.room);
    await this.recordAndBroadcast(runtime, 'room.ended', { endedAt: now });
    for (const s of [...runtime.students.values()]) {
      s.ws.close(1000, 'room_ended');
    }
    runtime.students.clear();
    runtime.pending.clear();
    return runtime.room;
  }

  async getSnapshot(roomId: string, claims: JwtClaims): Promise<RoomSnapshot | undefined> {
    const runtime = await this.ensureRuntime(roomId);
    if (!runtime) return undefined;
    return this.buildSnapshot(runtime, claims.role === 'teacher' || claims.role === 'admin' ? null : claims.sub);
  }

  async attachSocket(ws: WebSocket, claims: JwtClaims, roomId: string, afterSeq?: number, requestedSeat?: string): Promise<void> {
    const runtime = await this.ensureRuntime(roomId);
    if (!runtime || runtime.room.status !== 'live') {
      this.send(ws, { type: 'error', code: 'room_unavailable' });
      ws.close(4004, 'room_unavailable');
      return;
    }

    const isTeacher = (claims.role === 'teacher' || claims.role === 'admin') && runtime.room.teacherId === claims.sub;
    const members = await this.repo.listClassMembers(runtime.room.classId);
    const rosterEntry = members.find((m) => m.userId === claims.sub);

    let seat = rosterEntry?.seat ?? claims.seat ?? requestedSeat ?? '';
    let displayName = rosterEntry?.displayName ?? claims.name;
    if (!isTeacher && !seat) {
      const used = new Set([
        ...members.map((m) => m.seat),
        ...[...runtime.guestSeats.values()].map((g) => g.seat),
      ]);
      let next = 1;
      while (used.has(String(next))) next += 1;
      seat = String(next);
    }

    const session: SocketSession = {
      ws,
      claims,
      roomId,
      seat,
      displayName,
      hand: false,
      stuck: false,
      presence: 'active',
      lastSeen: Date.now(),
      admitted: isTeacher || runtime.room.autoAdmit || rosterEntry !== undefined || runtime.joinedStudentIds.has(claims.sub),
    };

    ws.on('pong', () => {
      session.lastSeen = Date.now();
    });

    if (isTeacher) {
      runtime.teachers.add(session);
    } else {
      const previous = runtime.students.get(claims.sub);
      if (previous && previous.ws !== ws) {
        previous.ws.close(4000, 'replaced_connection');
      }
      if (!rosterEntry) {
        runtime.guestSeats.set(claims.sub, { seat, displayName });
      }
      if (session.admitted) {
        runtime.students.set(claims.sub, session);
        runtime.joinedStudentIds.add(claims.sub);
        runtime.pending.delete(claims.sub);
      } else {
        runtime.pending.set(claims.sub, { session, requestedAt: Date.now() });
        this.send(ws, { type: 'admission.pending', roomId, seat, displayName });
        await this.bumpAndBroadcastRoster(runtime, 'admission.requested', {
          userId: claims.sub,
          seat,
          displayName,
        });
      }
    }

    ws.on('message', (raw, isBinary) => {
      session.lastSeen = Date.now();
      if (isBinary) {
        this.send(ws, { type: 'error', code: 'binary_not_supported' });
        return;
      }
      let frame: WsClientFrame;
      try {
        frame = JSON.parse(raw.toString('utf8')) as WsClientFrame;
      } catch {
        this.send(ws, { type: 'error', code: 'bad_json' });
        return;
      }
      if (frame.type === 'ping') {
        this.send(ws, { type: 'pong', ts: Date.now() });
        return;
      }
      void this.handleFrame(runtime, session, isTeacher, frame).catch((err: unknown) => {
        this.send(ws, {
          type: 'error',
          ...(frame.reqId ? { reqId: frame.reqId } : {}),
          code: err instanceof Error ? err.message : 'internal_error',
        });
      });
    });

    ws.on('close', () => {
      if (isTeacher) {
        runtime.teachers.delete(session);
      } else {
        if (runtime.students.get(claims.sub) === session) {
          runtime.students.delete(claims.sub);
          void this.bumpAndBroadcastRoster(runtime, 'student.offline', { userId: claims.sub, seat: session.seat });
        }
        if (runtime.pending.get(claims.sub)?.session === session) {
          runtime.pending.delete(claims.sub);
          void this.bumpAndBroadcastRoster(runtime, 'admission.withdrawn', { userId: claims.sub });
        }
      }
    });

    if (session.admitted) {
      if (!isTeacher) {
        await this.bumpAndBroadcastRoster(runtime, 'student.online', {
          userId: claims.sub,
          seat: session.seat,
          displayName: session.displayName,
        });
      }
      await this.sendSync(runtime, session, isTeacher, afterSeq);
    }
  }

  private async sendSync(
    runtime: RoomRuntime,
    session: SocketSession,
    isTeacher: boolean,
    afterSeq?: number,
  ): Promise<void> {
    if (typeof afterSeq === 'number' && afterSeq > 0 && afterSeq < runtime.room.seq) {
      const events = await this.repo.listRoomEventsSince(runtime.room.id, afterSeq, 150);
      if (events.length > 0 && events[0]!.seq === afterSeq + 1) {
        this.send(session.ws, {
          type: 'room.delta',
          roomId: runtime.room.id,
          seq: runtime.room.seq,
          events,
        });
        return;
      }
    }
    const snapshot = await this.buildSnapshot(runtime, isTeacher ? null : session.claims.sub);
    this.send(session.ws, {
      type: 'room.snapshot',
      seq: runtime.room.seq,
      snapshot,
    });
  }

  private async handleFrame(
    runtime: RoomRuntime,
    session: SocketSession,
    isTeacher: boolean,
    frame: WsClientFrame,
  ): Promise<void> {
    const ack = (ok: boolean, extra: Record<string, unknown> = {}) => {
      if (frame.reqId) {
        this.send(session.ws, { type: 'ack', reqId: frame.reqId, ok, ...extra });
      }
    };

    if (!session.admitted) {
      ack(false, { error: 'not_admitted' });
      return;
    }

    if (frame.type === 'sync.request') {
      const afterSeq = typeof frame['afterSeq'] === 'number' ? frame['afterSeq'] : undefined;
      await this.sendSync(runtime, session, isTeacher, afterSeq);
      ack(true);
      return;
    }

    if (isTeacher) {
      await this.handleTeacherFrame(runtime, session, frame, ack);
    } else {
      await this.handleStudentFrame(runtime, session, frame, ack);
    }
  }

  private async handleTeacherFrame(
    runtime: RoomRuntime,
    _session: SocketSession,
    frame: WsClientFrame,
    ack: (ok: boolean, extra?: Record<string, unknown>) => void,
  ): Promise<void> {
    const now = Date.now();
    switch (frame.type) {
      case 'admission.mode': {
        const autoAdmit = Boolean(frame['autoAdmit']);
        runtime.room = { ...runtime.room, autoAdmit, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'admission.mode', { autoAdmit });
        ack(true);
        return;
      }
      case 'admission.approve': {
        const userId = String(frame['userId'] ?? '');
        const accept = Boolean(frame['accept']);
        await this.resolvePending(runtime, userId, accept);
        ack(true);
        return;
      }
      case 'admission.approveAll': {
        for (const userId of [...runtime.pending.keys()]) {
          await this.resolvePending(runtime, userId, true);
        }
        ack(true);
        return;
      }
      case 'focus.set': {
        const mode = frame['mode'] as FocusMode;
        if (mode !== 'free' && mode !== 'answering' && mode !== 'locked') {
          ack(false, { error: 'bad_focus_mode' });
          return;
        }
        const message = typeof frame['message'] === 'string' ? frame['message'].slice(0, 60) : null;
        runtime.room = { ...runtime.room, focusMode: mode, focusMessage: message, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'focus.changed', { mode, message });
        ack(true);
        return;
      }
      case 'timer.set': {
        const seconds = typeof frame['seconds'] === 'number' && frame['seconds'] > 0 ? frame['seconds'] : null;
        const label = typeof frame['label'] === 'string' ? frame['label'].slice(0, 32) : null;
        const timerEndsAt = seconds === null ? null : now + seconds * 1000;
        runtime.room = { ...runtime.room, timerEndsAt, timerLabel: label, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'timer.changed', { timerEndsAt, label });
        ack(true);
        return;
      }
      case 'screen.set': {
        const mode = frame['mode'] as 'none' | 'static' | 'trtc';
        const frameUrl = typeof frame['frameUrl'] === 'string' ? frame['frameUrl'] : null;
        runtime.room = {
          ...runtime.room,
          screenMode: mode === 'static' || mode === 'trtc' ? mode : 'none',
          screenFrameUrl: mode === 'static' ? frameUrl : null,
          seq: runtime.room.seq + 1,
        };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'screen.changed', {
          mode: runtime.room.screenMode,
          frameUrl: runtime.room.screenFrameUrl,
        });
        ack(true);
        return;
      }
      case 'items.open': {
        const rawItems = Array.isArray(frame['items']) ? (frame['items'] as Record<string, unknown>[]) : [];
        if (rawItems.length === 0 || rawItems.length > 50) {
          ack(false, { error: 'bad_items' });
          return;
        }
        const setId = rawItems.length > 1 ? `set_${randomUUID().slice(0, 12)}` : null;
        const exerciseTitle = typeof frame['exerciseTitle'] === 'string' ? frame['exerciseTitle'].slice(0, 80) : null;
        const module: PracticeModule = frame['module'] === 'interactive' ? 'interactive' : 'quiz';
        const allowChange = frame['allowChange'] !== false;
        const timerSeconds = typeof frame['timerSeconds'] === 'number' && frame['timerSeconds'] > 0 ? frame['timerSeconds'] : null;
        const timerEndsAt = timerSeconds === null ? null : now + timerSeconds * 1000;

        const records: RoomItemRecord[] = rawItems.map((raw, idx) => ({
          id: `itm_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
          roomId: runtime.room.id,
          setId,
          exerciseTitle,
          module,
          kind: (raw['kind'] as ItemKind) || 'choice',
          stem: String(raw['stem'] ?? ''),
          options: Array.isArray(raw['options'])
            ? (raw['options'] as { key: string; text: string }[])
            : [],
          figureUrls: Array.isArray(raw['figureUrls']) ? (raw['figureUrls'] as string[]) : [],
          status: 'open',
          allowChange,
          key: (raw['key'] as AnswerKey) ?? { kind: 'none' },
          openedAt: now + idx,
          timerEndsAt,
        }));
        await this.repo.addRoomItems(records);
        runtime.room = { ...runtime.room, focusMode: 'answering', seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'items.opened', {
          itemIds: records.map((r) => r.id),
          exerciseTitle,
          module,
        });
        await this.broadcastFreshSnapshots(runtime);
        ack(true, { itemIds: records.map((r) => r.id) });
        return;
      }
      case 'items.close': {
        const items = await this.repo.listRoomItems(runtime.room.id);
        for (const item of items) {
          if (item.status === 'open') {
            await this.repo.updateRoomItem({ ...item, status: 'closed' });
          }
        }
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'items.closed', {});
        await this.broadcastFreshSnapshots(runtime);
        ack(true);
        return;
      }
      case 'item.reveal': {
        const itemId = String(frame['itemId'] ?? '');
        const items = await this.repo.listRoomItems(runtime.room.id);
        const target = items.find((i) => i.id === itemId);
        if (!target) {
          ack(false, { error: 'item_not_found' });
          return;
        }
        await this.repo.updateRoomItem({ ...target, status: 'revealed' });
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'item.revealed', { itemId, key: target.key });
        await this.broadcastFreshSnapshots(runtime);
        ack(true);
        return;
      }
      case 'item.correct': {
        const itemId = String(frame['itemId'] ?? '');
        const newKey = frame['key'] as AnswerKey | undefined;
        const items = await this.repo.listRoomItems(runtime.room.id);
        const target = items.find((i) => i.id === itemId);
        if (!target || !newKey) {
          ack(false, { error: 'item_not_found' });
          return;
        }
        await this.repo.updateRoomItem({ ...target, key: newKey });
        const subs = await this.repo.listSubmissions(runtime.room.id);
        for (const sub of subs) {
          if (sub.itemId === itemId) {
            await this.repo.upsertSubmission({
              ...sub,
              clientMsgId: `${sub.clientMsgId}_regrade_${now}`,
              isCorrect: judgeObjective(newKey, sub.answer),
            });
          }
        }
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'item.corrected', { itemId, key: newKey });
        await this.broadcastFreshSnapshots(runtime);
        ack(true);
        return;
      }
      case 'item.void': {
        const itemId = String(frame['itemId'] ?? '');
        const items = await this.repo.listRoomItems(runtime.room.id);
        const target = items.find((i) => i.id === itemId);
        if (!target) {
          ack(false, { error: 'item_not_found' });
          return;
        }
        await this.repo.updateRoomItem({ ...target, status: 'voided' });
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'item.voided', { itemId });
        await this.broadcastFreshSnapshots(runtime);
        ack(true);
        return;
      }
      case 'pick': {
        const fromHands = Boolean(frame['fromHands']);
        const online = [...runtime.students.values()];
        const pool = fromHands ? online.filter((s) => s.hand) : online;
        if (pool.length === 0) {
          ack(false, { error: 'no_candidates' });
          return;
        }
        const chosen = pool[randomInt(0, pool.length)]!;
        chosen.hand = false;
        runtime.lastPick = {
          userId: chosen.claims.sub,
          seat: chosen.seat,
          displayName: chosen.displayName,
          at: now,
        };
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'student.picked', runtime.lastPick);
        ack(true, { picked: runtime.lastPick });
        return;
      }
      case 'buzz.open': {
        const windowMs = typeof frame['windowMs'] === 'number' ? Math.min(30_000, Math.max(3000, frame['windowMs'])) : 10_000;
        if (runtime.buzzTimer) clearTimeout(runtime.buzzTimer);
        const buzz: BuzzState = {
          buzzId: `buz_${randomUUID().slice(0, 10)}`,
          openedAt: now,
          closesAt: now + windowMs,
          winner: null,
          closed: false,
        };
        runtime.buzz = buzz;
        runtime.buzzTimer = setTimeout(() => {
          if (runtime.buzz?.buzzId === buzz.buzzId && !runtime.buzz.closed) {
            runtime.buzz = { ...runtime.buzz, closed: true };
            void this.recordAndBroadcast(runtime, 'buzz.closed', { buzzId: buzz.buzzId, winner: runtime.buzz.winner });
          }
        }, windowMs);
        runtime.buzzTimer.unref();
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'buzz.opened', { ...buzz });
        ack(true, { buzzId: buzz.buzzId });
        return;
      }
      case 'buzz.cancel': {
        if (runtime.buzzTimer) clearTimeout(runtime.buzzTimer);
        runtime.buzz = null;
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        await this.recordAndBroadcast(runtime, 'buzz.cancelled', {});
        ack(true);
        return;
      }
      case 'view.start': {
        const studentId = String(frame['studentId'] ?? '');
        runtime.viewingStudentId = studentId || null;
        const target = runtime.students.get(studentId);
        if (target) {
          this.send(target.ws, { type: 'work.watch', active: true });
        }
        ack(true);
        return;
      }
      case 'view.stop': {
        if (runtime.viewingStudentId) {
          const prev = runtime.students.get(runtime.viewingStudentId);
          if (prev) this.send(prev.ws, { type: 'work.watch', active: false });
        }
        runtime.viewingStudentId = null;
        ack(true);
        return;
      }
      case 'room.end': {
        await this.endRoom(runtime.room.id, runtime.room.teacherId);
        ack(true);
        return;
      }
      default:
        ack(false, { error: 'unknown_command' });
    }
  }

  private async handleStudentFrame(
    runtime: RoomRuntime,
    session: SocketSession,
    frame: WsClientFrame,
    ack: (ok: boolean, extra?: Record<string, unknown>) => void,
  ): Promise<void> {
    const now = Date.now();
    switch (frame.type) {
      case 'answer.submit': {
        const itemId = String(frame['itemId'] ?? '');
        const clientMsgId = String(frame['clientMsgId'] ?? randomUUID());
        const answer = frame['answer'] as StudentAnswer | undefined;
        if (!itemId || !answer || typeof answer !== 'object') {
          ack(false, { error: 'bad_submission' });
          return;
        }
        const items = await this.repo.listRoomItems(runtime.room.id);
        const item = items.find((i) => i.id === itemId);
        if (!item) {
          ack(false, { error: 'item_not_found' });
          return;
        }
        if (item.status === 'voided' || item.status === 'revealed') {
          this.send(session.ws, { type: 'answer.ack', itemId, clientMsgId, status: 'rejected_locked' });
          ack(false, { error: 'item_locked' });
          return;
        }
        const isLate = item.status === 'closed' || (item.timerEndsAt !== null && now > item.timerEndsAt);
        const isCorrect = judgeObjective(item.key, answer);
        const sub: SubmissionRecord = {
          id: `sub_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
          roomId: runtime.room.id,
          itemId,
          studentId: session.claims.sub,
          seat: session.seat,
          clientMsgId,
          answer,
          isCorrect,
          isLate,
          submittedAt: now,
        };
        const saved = await this.repo.upsertSubmission(sub);
        this.send(session.ws, {
          type: 'answer.ack',
          itemId,
          clientMsgId,
          status: saved.duplicate ? 'duplicate' : isLate ? 'accepted_late' : 'accepted',
          submittedAt: saved.record.submittedAt,
        });
        ack(true, { duplicate: saved.duplicate });
        if (!saved.duplicate) {
          runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
          await this.repo.updateRoom(runtime.room);
          await this.recordAndBroadcastTeachers(runtime, 'submission.received', {
            itemId,
            studentId: session.claims.sub,
            seat: session.seat,
            isCorrect,
            isLate,
            submittedAt: saved.record.submittedAt,
          });
          await this.broadcastTeacherSnapshots(runtime);
        }
        return;
      }
      case 'signal.set': {
        if (typeof frame['hand'] === 'boolean') session.hand = frame['hand'];
        if (typeof frame['stuck'] === 'boolean') session.stuck = frame['stuck'];
        await this.bumpAndBroadcastRoster(runtime, 'student.signal', {
          userId: session.claims.sub,
          seat: session.seat,
          hand: session.hand,
          stuck: session.stuck,
        });
        ack(true);
        return;
      }
      case 'presence.set': {
        session.presence = frame['state'] === 'background' ? 'background' : 'active';
        await this.bumpAndBroadcastRoster(runtime, 'student.presence', {
          userId: session.claims.sub,
          presence: session.presence,
        });
        ack(true);
        return;
      }
      case 'buzz.tap': {
        if (!runtime.buzz || runtime.buzz.closed || runtime.buzz.winner !== null || now > runtime.buzz.closesAt) {
          this.send(session.ws, { type: 'buzz.result', result: 'too_late' });
          ack(true, { result: 'too_late' });
          return;
        }
        runtime.buzz = {
          ...runtime.buzz,
          winner: {
            userId: session.claims.sub,
            seat: session.seat,
            displayName: session.displayName,
          },
          closed: true,
        };
        if (runtime.buzzTimer) clearTimeout(runtime.buzzTimer);
        runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
        await this.repo.updateRoom(runtime.room);
        this.send(session.ws, { type: 'buzz.result', result: 'won' });
        await this.recordAndBroadcast(runtime, 'buzz.won', { ...runtime.buzz });
        ack(true, { result: 'won' });
        return;
      }
      case 'work.frame': {
        if (runtime.viewingStudentId !== session.claims.sub) {
          ack(false, { error: 'not_watching' });
          return;
        }
        for (const teacher of runtime.teachers) {
          this.send(teacher.ws, {
            type: 'work.frame',
            studentId: session.claims.sub,
            seat: session.seat,
            displayName: session.displayName,
            itemId: frame['itemId'] ?? null,
            draft: frame['draft'] ?? null,
            ink: frame['ink'] ?? [],
            ts: now,
          });
        }
        ack(true);
        return;
      }
      default:
        ack(false, { error: 'unknown_student_frame' });
    }
  }

  private async resolvePending(runtime: RoomRuntime, userId: string, accept: boolean): Promise<void> {
    const entry = runtime.pending.get(userId);
    if (!entry) return;
    runtime.pending.delete(userId);
    if (accept) {
      entry.session.admitted = true;
      runtime.students.set(userId, entry.session);
      runtime.joinedStudentIds.add(userId);
      await this.bumpAndBroadcastRoster(runtime, 'admission.approved', {
        userId,
        seat: entry.session.seat,
        displayName: entry.session.displayName,
      });
      await this.sendSync(runtime, entry.session, false);
    } else {
      this.send(entry.session.ws, { type: 'admission.rejected', reason: 'teacher_declined' });
      entry.session.ws.close(4003, 'teacher_declined');
      await this.bumpAndBroadcastRoster(runtime, 'admission.declined', { userId });
    }
  }

  private async ensureRuntime(roomId: string): Promise<RoomRuntime | undefined> {
    const existing = this.rooms.get(roomId);
    if (existing) return existing;
    const room = await this.repo.getRoomById(roomId);
    if (!room) return undefined;
    const cls = await this.repo.getClassById(room.classId);
    const runtime: RoomRuntime = {
      room,
      className: cls?.name ?? '课堂',
      teachers: new Set(),
      students: new Map(),
      joinedStudentIds: new Set(),
      guestSeats: new Map(),
      pending: new Map(),
      buzz: null,
      buzzTimer: undefined,
      lastPick: null,
      viewingStudentId: null,
    };
    this.rooms.set(roomId, runtime);
    return runtime;
  }

  private async buildSnapshot(runtime: RoomRuntime, studentId: string | null): Promise<RoomSnapshot> {
    const [members, items, submissions] = await Promise.all([
      this.repo.listClassMembers(runtime.room.classId),
      this.repo.listRoomItems(runtime.room.id),
      this.repo.listSubmissions(runtime.room.id),
    ]);

    const openItemIds = new Set(items.filter((i) => i.status === 'open').map((i) => i.id));
    const subByStudentOpen = new Map<string, number>();
    for (const s of submissions) {
      if (openItemIds.has(s.itemId)) {
        subByStudentOpen.set(s.studentId, (subByStudentOpen.get(s.studentId) ?? 0) + 1);
      }
    }

    const studentsMap = new Map<string, StudentLivePresence>();
    for (const m of members) {
      const live = runtime.students.get(m.userId);
      studentsMap.set(m.userId, {
        userId: m.userId,
        seat: m.seat,
        displayName: m.displayName,
        online: live !== undefined,
        joined: live !== undefined || runtime.joinedStudentIds.has(m.userId),
        hand: live?.hand ?? false,
        stuck: live?.stuck ?? false,
        presence: live ? live.presence : 'offline',
        submittedOpen: subByStudentOpen.get(m.userId) ?? 0,
        openCount: openItemIds.size,
      });
    }
    for (const [uid, guest] of runtime.guestSeats) {
      if (studentsMap.has(uid)) continue;
      const live = runtime.students.get(uid);
      studentsMap.set(uid, {
        userId: uid,
        seat: guest.seat,
        displayName: guest.displayName,
        online: live !== undefined,
        joined: live !== undefined || runtime.joinedStudentIds.has(uid),
        hand: live?.hand ?? false,
        stuck: live?.stuck ?? false,
        presence: live ? live.presence : 'offline',
        submittedOpen: subByStudentOpen.get(uid) ?? 0,
        openCount: openItemIds.size,
      });
    }

    const students = [...studentsMap.values()].sort((a, b) => Number(a.seat) - Number(b.seat));
    const pending: PendingAdmission[] =
      studentId === null
        ? [...runtime.pending.entries()].map(([userId, p]) => ({
            userId,
            seat: p.session.seat,
            displayName: p.session.displayName,
            requestedAt: p.requestedAt,
          }))
        : [];

    const itemViews: RoomItemView[] = items.map((item) => {
      const itemSubs = submissions.filter((s) => s.itemId === item.id);
      const distMap = new Map<string, { label: string; count: number; correct: boolean | null }>();
      for (const s of itemSubs) {
        const label = answerDisplayLabel(s.answer) || '-';
        const prev = distMap.get(label) ?? { label, count: 0, correct: null };
        prev.count += 1;
        if (item.status === 'revealed' && s.isCorrect !== null) prev.correct = s.isCorrect;
        distMap.set(label, prev);
      }
      const mySub = studentId ? itemSubs.find((s) => s.studentId === studentId) : undefined;
      return {
        id: item.id,
        setId: item.setId,
        exerciseTitle: item.exerciseTitle,
        module: item.module,
        kind: item.kind,
        stem: item.stem,
        options: item.options,
        figureUrls: item.figureUrls,
        status: item.status,
        allowChange: item.allowChange,
        openedAt: item.openedAt,
        timerEndsAt: item.timerEndsAt,
        ...(studentId === null || item.status === 'revealed' ? { key: item.key } : {}),
        submittedCount: itemSubs.length,
        correctCount: itemSubs.filter((s) => s.isCorrect === true).length,
        wrongCount: itemSubs.filter((s) => s.isCorrect === false).length,
        distribution: [...distMap.values()].sort((a, b) => b.count - a.count),
        ...(mySub ? { mySubmission: mySub } : {}),
      };
    });

    return {
      room: runtime.room,
      className: runtime.className,
      students: studentId === null ? students : students.filter((s) => s.userId === studentId),
      pending,
      items: itemViews,
      buzz: runtime.buzz,
      lastPick: runtime.lastPick,
      viewingStudentId: studentId === null ? runtime.viewingStudentId : runtime.viewingStudentId === studentId ? studentId : null,
      counts: {
        roster: students.length,
        joined: students.filter((s) => s.joined).length,
        online: students.filter((s) => s.online).length,
        hands: students.filter((s) => s.hand).length,
        stuck: students.filter((s) => s.stuck).length,
        pending: runtime.pending.size,
      },
    };
  }

  private async bumpAndBroadcastRoster(
    runtime: RoomRuntime,
    type: string,
    payload: Record<string, unknown>,
  ): Promise<void> {
    runtime.room = { ...runtime.room, seq: runtime.room.seq + 1 };
    await this.repo.updateRoom(runtime.room);
    await this.recordAndBroadcastTeachers(runtime, type, payload);
    await this.broadcastTeacherSnapshots(runtime);
  }

  private async recordAndBroadcast(
    runtime: RoomRuntime,
    type: string,
    payload: Record<string, unknown>,
  ): Promise<void> {
    const event = {
      roomId: runtime.room.id,
      seq: runtime.room.seq,
      type,
      payload,
      createdAt: Date.now(),
    };
    await this.repo.appendRoomEvent(event);
    const frame: WsServerFrame = { type: 'room.event', seq: event.seq, event };
    for (const s of [...runtime.teachers, ...runtime.students.values()]) {
      this.send(s.ws, frame);
    }
  }

  private async recordAndBroadcastTeachers(
    runtime: RoomRuntime,
    type: string,
    payload: Record<string, unknown>,
  ): Promise<void> {
    const event = {
      roomId: runtime.room.id,
      seq: runtime.room.seq,
      type,
      payload,
      createdAt: Date.now(),
    };
    await this.repo.appendRoomEvent(event);
    const frame: WsServerFrame = { type: 'room.event', seq: event.seq, event };
    for (const teacher of runtime.teachers) {
      this.send(teacher.ws, frame);
    }
  }

  private async broadcastTeacherSnapshots(runtime: RoomRuntime): Promise<void> {
    if (runtime.teachers.size === 0) return;
    const snapshot = await this.buildSnapshot(runtime, null);
    for (const teacher of runtime.teachers) {
      this.send(teacher.ws, { type: 'room.snapshot', seq: runtime.room.seq, snapshot });
    }
  }

  private async broadcastFreshSnapshots(runtime: RoomRuntime): Promise<void> {
    await this.broadcastTeacherSnapshots(runtime);
    for (const [uid, student] of runtime.students) {
      const snap = await this.buildSnapshot(runtime, uid);
      this.send(student.ws, { type: 'room.snapshot', seq: runtime.room.seq, snapshot: snap });
    }
  }

  private send(ws: WebSocket, frame: WsServerFrame): void {
    if (ws.readyState === ws.OPEN) {
      ws.send(JSON.stringify(frame));
    }
  }
}
