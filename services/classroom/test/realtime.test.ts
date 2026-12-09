import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { WebSocket } from 'ws';
import type { ServiceConfig } from '../src/config.js';
import { MemoryRepository } from '../src/db/repository.js';
import { startClassroomServer, type ClassroomServerHandle } from '../src/http/server.js';

const cleanups: (() => Promise<void> | void)[] = [];

afterEach(async () => {
  while (cleanups.length > 0) {
    const fn = cleanups.pop()!;
    await fn();
  }
});

function createClient(url: string) {
  return new Promise<{
    ws: WebSocket;
    send: (frame: Record<string, unknown>) => void;
    next: (predicate?: (frame: Record<string, unknown>) => boolean, timeoutMs?: number) => Promise<Record<string, unknown>>;
    close: () => void;
  }>((resolve, reject) => {
    const ws = new WebSocket(url);
    const queue: Record<string, unknown>[] = [];
    const waiters: ((frame: Record<string, unknown>) => boolean)[] = [];
    ws.on('message', (data) => {
      const frame = JSON.parse(data.toString('utf8')) as Record<string, unknown>;
      for (let i = 0; i < waiters.length; i += 1) {
        if (waiters[i]!(frame)) {
          waiters.splice(i, 1);
          return;
        }
      }
      queue.push(frame);
    });
    ws.once('open', () => {
      resolve({
        ws,
        send: (frame) => ws.send(JSON.stringify(frame)),
        next: (predicate = () => true, timeoutMs = 4000) => {
          const idx = queue.findIndex(predicate);
          if (idx >= 0) return Promise.resolve(queue.splice(idx, 1)[0]!);
          return new Promise((res, rej) => {
            const timer = setTimeout(() => rej(new Error('ws_timeout')), timeoutMs);
            const check = (frame: Record<string, unknown>) => {
              if (!predicate(frame)) return false;
              clearTimeout(timer);
              res(frame);
              return true;
            };
            waiters.push(check);
          });
        },
        close: () => ws.close(),
      });
    });
    ws.once('error', reject);
  });
}

async function bootServer(): Promise<{ handle: ClassroomServerHandle; base: string; wsUrl: string }> {
  const dir = mkdtempSync(join(tmpdir(), 'aiclass-v2-test-'));
  cleanups.push(() => rmSync(dir, { recursive: true, force: true }));
  const config: ServiceConfig = {
    host: '127.0.0.1',
    port: 0,
    publicOrigin: 'http://127.0.0.1',
    jwtSecret: 'test-jwt-secret-must-be-at-least-32-chars-long',
    accessTokenTtlSeconds: 900,
    refreshTokenTtlSeconds: 86400,
    dataDir: dir,
    cos: {
      bucket: 'aiclass-1250000000',
      region: 'ap-guangzhou',
      secretId: 'AKIDtest',
      secretKey: 'SecretTest',
    },
    trtc: {
      sdkAppId: 1400000001,
      secretKey: 'trtc-test-secret',
      expireSeconds: 3600,
    },
  };
  const handle = await startClassroomServer(config, new MemoryRepository());
  cleanups.push(() => handle.close());
  return {
    handle,
    base: `http://127.0.0.1:${handle.port}`,
    wsUrl: `ws://127.0.0.1:${handle.port}/v2/ws`,
  };
}

describe('Cloud-First Multi-Room Realtime Classroom v2', () => {
  it('supports device-code login, rotating refresh tokens, concurrent multi-room isolation, auto-join, 6-digit code, unified WS, idempotent submissions, live ink, COS presign & TRTC tokens', async () => {
    const { base, wsUrl } = await bootServer();
    const api = async (path: string, method = 'GET', body?: unknown, token?: string) => {
      const res = await fetch(`${base}${path}`, {
        method,
        headers: {
          ...(body ? { 'content-type': 'application/json' } : {}),
          ...(token ? { authorization: `Bearer ${token}` } : {}),
        },
        ...(body ? { body: JSON.stringify(body) } : {}),
      });
      return { status: res.status, data: (await res.json()) as Record<string, unknown> };
    };

    const t1 = await api('/v2/auth/register', 'POST', {
      username: 'teacher_a',
      password: 'password123',
      displayName: '张老师',
      role: 'teacher',
    });
    expect(t1.status).toBe(201);
    const teacherAToken = String(t1.data['accessToken']);
    const teacherARefresh = String(t1.data['refreshToken']);

    const refreshed = await api('/v2/auth/refresh', 'POST', { refreshToken: teacherARefresh });
    expect(refreshed.status).toBe(200);
    const replayRefreshed = await api('/v2/auth/refresh', 'POST', { refreshToken: teacherARefresh });
    expect(replayRefreshed.status).toBe(401);

    const devCode = await api('/v2/auth/device-code', 'POST', {});
    expect(devCode.status).toBe(200);
    const pendingPoll = await api(`/v2/auth/device-poll?deviceCode=${String(devCode.data['deviceCode'])}`);
    expect(pendingPoll.data['status']).toBe('pending');
    expect(
      (await api('/v2/auth/device-approve', 'POST', { userCode: devCode.data['userCode'] }, teacherAToken)).status,
    ).toBe(200);
    const approvedPoll = await api(`/v2/auth/device-poll?deviceCode=${String(devCode.data['deviceCode'])}`);
    expect(approvedPoll.data['status']).toBe('approved');
    expect(typeof approvedPoll.data['accessToken']).toBe('string');

    const t2 = await api('/v2/auth/register', 'POST', {
      username: 'teacher_b',
      password: 'password123',
      displayName: '李老师',
      role: 'teacher',
    });
    const teacherBToken = String(t2.data['accessToken']);

    const s1 = await api('/v2/auth/register', 'POST', {
      username: 'student_1',
      password: 'password123',
      displayName: '小明',
      role: 'student',
    });
    const student1Token = String(s1.data['accessToken']);
    const student1Id = String((s1.data['user'] as Record<string, unknown>)['id']);

    const s2 = await api('/v2/auth/register', 'POST', {
      username: 'student_2',
      password: 'password123',
      displayName: '小红',
      role: 'student',
    });
    const student2Token = String(s2.data['accessToken']);

    const clsA = await api('/v2/classes', 'POST', { name: '八年级1班', grade: 'grade8' }, teacherAToken);
    const classAId = String((clsA.data['class'] as Record<string, unknown>)['id']);
    await api(
      `/v2/classes/${classAId}/members/import`,
      'POST',
      { members: [{ userId: student1Id, seat: '1', displayName: '小明' }] },
      teacherAToken,
    );

    const clsB = await api('/v2/classes', 'POST', { name: '八年级2班', grade: 'grade8' }, teacherBToken);
    const classBId = String((clsB.data['class'] as Record<string, unknown>)['id']);

    const roomARes = await api('/v2/rooms', 'POST', { classId: classAId, title: '勾股定理' }, teacherAToken);
    const roomBRes = await api('/v2/rooms', 'POST', { classId: classBId, title: '一次函数' }, teacherBToken);
    expect(roomARes.status).toBe(201);
    expect(roomBRes.status).toBe(201);
    const roomA = roomARes.data['room'] as Record<string, unknown>;
    const roomB = roomBRes.data['room'] as Record<string, unknown>;
    expect(roomA['joinCode']).toMatch(/^\d{6}$/);
    expect(roomB['joinCode']).toMatch(/^\d{6}$/);
    expect(roomA['joinCode']).not.toBe(roomB['joinCode']);

    const liveForStudent1 = await api('/v2/classes/live', 'GET', undefined, student1Token);
    expect((liveForStudent1.data['rooms'] as unknown[]).length).toBe(1);
    expect((liveForStudent1.data['rooms'] as Record<string, unknown>[])[0]!['roomId']).toBe(roomA['id']);

    const joinByCode = await api('/v2/rooms/join-by-code', 'POST', { code: roomA['joinCode'] }, student2Token);
    expect(joinByCode.status).toBe(200);
    expect(joinByCode.data['roomId']).toBe(roomA['id']);

    const guestResolve = await api('/v2/rooms/resolve-code', 'POST', {
      code: roomA['joinCode'],
      installId: 'pad_guest_install_12345',
      seat: '09',
      displayName: '访客小华',
    });
    expect(guestResolve.status).toBe(200);
    expect(typeof guestResolve.data['accessToken']).toBe('string');
    const guestWs = await createClient(wsUrl);
    cleanups.push(() => guestWs.close());
    guestWs.send({ type: 'auth', token: guestResolve.data['accessToken'], roomId: roomA['id'], seat: '09' });
    const guestSnap = await guestWs.next((f) => f['type'] === 'room.snapshot');
    expect(((guestSnap['snapshot'] as Record<string, unknown>)['room'] as Record<string, unknown>)['id']).toBe(roomA['id']);

    const teacherWs = await createClient(wsUrl);
    const studentWs = await createClient(wsUrl);
    cleanups.push(() => teacherWs.close(), () => studentWs.close());

    teacherWs.send({ type: 'auth', token: teacherAToken, roomId: roomA['id'] });
    const tSnap = await teacherWs.next((f) => f['type'] === 'room.snapshot');
    expect(((tSnap['snapshot'] as Record<string, unknown>)['room'] as Record<string, unknown>)['id']).toBe(roomA['id']);

    studentWs.send({ type: 'auth', token: student1Token, roomId: roomA['id'] });
    const sSnap = await studentWs.next((f) => f['type'] === 'room.snapshot');
    expect(((sSnap['snapshot'] as Record<string, unknown>)['room'] as Record<string, unknown>)['id']).toBe(roomA['id']);

    teacherWs.send({
      type: 'items.open',
      reqId: 'open-1',
      exerciseTitle: '随堂小测',
      module: 'quiz',
      items: [
        {
          kind: 'choice',
          stem: '3² + 4² = ?',
          options: [
            { key: 'a', text: '20' },
            { key: 'b', text: '25' },
          ],
          key: { kind: 'choice', option: 'b' },
        },
      ],
    });
    const openAck = await teacherWs.next((f) => f['type'] === 'ack' && f['reqId'] === 'open-1');
    expect(openAck['ok']).toBe(true);
    const itemId = (openAck['itemIds'] as string[])[0]!;

    const sItemSnap = await studentWs.next(
      (f) => f['type'] === 'room.snapshot' && (((f['snapshot'] as Record<string, unknown>)['items'] as unknown[]).length === 1),
    );
    const studentItem = ((sItemSnap['snapshot'] as Record<string, unknown>)['items'] as Record<string, unknown>[])[0]!;
    expect(studentItem['key']).toBeUndefined();

    studentWs.send({
      type: 'answer.submit',
      reqId: 'sub-1',
      itemId,
      clientMsgId: 'msg-idem-1',
      answer: { kind: 'choice', option: 'b' },
    });
    const ack1 = await studentWs.next((f) => f['type'] === 'answer.ack' && f['clientMsgId'] === 'msg-idem-1');
    expect(ack1['status']).toBe('accepted');

    studentWs.send({
      type: 'answer.submit',
      reqId: 'sub-2',
      itemId,
      clientMsgId: 'msg-idem-1',
      answer: { kind: 'choice', option: 'b' },
    });
    const ack2 = await studentWs.next((f) => f['type'] === 'answer.ack' && f['clientMsgId'] === 'msg-idem-1');
    expect(ack2['status']).toBe('duplicate');

    const tSubSnap = await teacherWs.next(
      (f) =>
        f['type'] === 'room.snapshot' &&
        (((f['snapshot'] as Record<string, unknown>)['items'] as Record<string, unknown>[])[0]?.['submittedCount'] === 1),
    );
    const tItem = ((tSubSnap['snapshot'] as Record<string, unknown>)['items'] as Record<string, unknown>[])[0]!;
    expect(tItem['correctCount']).toBe(1);

    teacherWs.send({ type: 'view.start', reqId: 'v-1', studentId: student1Id });
    await studentWs.next((f) => f['type'] === 'work.watch' && f['active'] === true);
    studentWs.send({ type: 'work.frame', itemId, ink: [{ x: 10, y: 20 }] });
    const workFrame = await teacherWs.next((f) => f['type'] === 'work.frame');
    expect(workFrame['studentId']).toBe(student1Id);

    const cosRes = await api('/v2/media/presign-upload', 'POST', { scope: 'figures', mime: 'image/png' }, teacherAToken);
    expect(cosRes.status).toBe(200);
    expect(cosRes.data['mode']).toBe('cos');

    const rtcTeacher = await api(`/v2/rooms/${String(roomA['id'])}/rtc-token`, 'POST', {}, teacherAToken);
    expect(rtcTeacher.data['enabled']).toBe(true);
    expect(rtcTeacher.data['role']).toBe('anchor');

    const rtcStudent = await api(`/v2/rooms/${String(roomA['id'])}/rtc-token`, 'POST', {}, student1Token);
    expect(rtcStudent.data['enabled']).toBe(true);
    expect(rtcStudent.data['role']).toBe('audience');

    const snapRoomB = await api(`/v2/rooms/${String(roomB['id'])}/snapshot`, 'GET', undefined, teacherBToken);
    expect(((snapRoomB.data['snapshot'] as Record<string, unknown>)['items'] as unknown[]).length).toBe(0);
  });
});
