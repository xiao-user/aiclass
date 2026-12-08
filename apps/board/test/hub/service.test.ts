import { createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { request } from 'node:https';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import type { TLSSocket } from 'node:tls';
import type { ClientFrame, HubFrame } from '@aiclass/classroom-protocol';
import { afterEach, describe, expect, it } from 'vitest';
import WebSocket from 'ws';
import { startCloudClassroom } from '../../src/main/hub/cloud';
import { seededRandom, uuid } from '../../src/main/hub/core/ids';
import { ProtocolValidator } from '../../src/main/hub/protocol-validator';
import { HubService, bindingProof } from '../../src/main/hub/service';
import { plainSecretBox } from '../../scripts/plain-secret-box';
import { choiceItem } from './driver';

const PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);
const validator = new ProtocolValidator();
const cleanups: (() => Promise<void> | void)[] = [];

afterEach(async () => {
  for (const cleanup of cleanups.splice(0).reverse()) await cleanup();
});

async function startHub(dir?: string) {
  const root = dir ?? mkdtempSync(join(tmpdir(), 'aiclass-hub-'));
  if (dir === undefined) cleanups.push(() => rmSync(root, { recursive: true, force: true }));
  const hub = await HubService.start({
    paths: { root },
    box: plainSecretBox,
    validator,
    port: 0,
    host: '127.0.0.1',
    addresses: () => ['127.0.0.1'],
    random: seededRandom(Date.now() % 1000),
    selfCheck: true,
    buzz: { armMinMs: 30, armMaxMs: 30, windowMs: 400 },
  });
  cleanups.push(() => hub.close());
  return { hub, root };
}

class Student {
  readonly frames: HubFrame[] = [];
  seq = 0;
  readonly installId = uuid();
  private readonly ws: WebSocket;
  peerFingerprint = '';

  private constructor(ws: WebSocket) {
    this.ws = ws;
    ws.on('message', (data) => this.frames.push(JSON.parse((data as Buffer).toString('utf8')) as HubFrame));
  }

  static connect(port: number, proxyBackend = false): Promise<Student> {
    return new Promise((resolve, reject) => {
      const url = `${proxyBackend ? 'ws' : 'wss'}://127.0.0.1:${port}/classroom/v1`;
      const ws = new WebSocket(url, { rejectUnauthorized: false });
      const student = new Student(ws);
      ws.on('upgrade', (response) => {
        if (proxyBackend) return;
        const raw = (response.socket as TLSSocket).getPeerCertificate().raw;
        student.peerFingerprint = createHash('sha256').update(raw).digest('base64url');
      });
      ws.once('open', () => resolve(student));
      ws.once('error', reject);
    });
  }

  send(frame: Omit<ClientFrame, 'v' | 'id' | 'seq' | 'sentAt'> & { seq?: number }): number {
    const seq = frame.seq ?? (this.seq += 1);
    const full = {
      v: 1,
      id: '01JD3Q7Z0000000000000' + String(seq).padStart(5, '0'),
      sentAt: new Date().toISOString(),
      ...frame,
      seq,
    };
    expect(validator.checkClientFrame(full as ClientFrame)).toBeUndefined();
    this.ws.send(JSON.stringify(full));
    return seq;
  }

  raw(text: string): void {
    this.ws.send(text);
  }

  async next<T extends HubFrame['type']>(type: T, from = 0): Promise<Extract<HubFrame, { type: T }>> {
    for (let i = 0; i < 200; i += 1) {
      const frame = this.frames.slice(from).find((f) => f.type === type);
      if (frame !== undefined) return frame as Extract<HubFrame, { type: T }>;
      await new Promise((r) => setTimeout(r, 10));
    }
    throw new Error(`没等到 ${type}；收到：${this.frames.map((f) => f.type).join(', ')}`);
  }

  close(): Promise<void> {
    if (this.ws.readyState === WebSocket.CLOSED) return Promise.resolve();
    return new Promise((resolve) => {
      this.ws.once('close', () => resolve());
      this.ws.close();
    });
  }
}

function joinRequest(hub: HubService, student: Student, extra: { seat?: string; bindingProof?: string }) {
  const lesson = hub.lesson!;
  return {
    type: 'join.request' as const,
    lessonId: lesson.lessonId,
    body: {
      joinToken: lesson.joinToken,
      installId: student.installId,
      platform: 'ios' as const,
      appVersion: '1.0.0',
      focus: 'none' as const,
      protocols: [1],
      ...extra,
    },
  };
}

function httpRequest(port: number, method: string, path: string, token?: string, body?: Buffer) {
  return new Promise<{ status: number; body: Buffer }>((resolve, reject) => {
    const req = request(
      {
        host: '127.0.0.1',
        port,
        method,
        path,
        rejectUnauthorized: false,
        headers: token === undefined ? {} : { authorization: `Bearer ${token}` },
      },
      (res) => {
        const chunks: Buffer[] = [];
        res.on('data', (chunk: Buffer) => chunks.push(chunk));
        res.on('end', () => resolve({ status: res.statusCode ?? 0, body: Buffer.concat(chunks) }));
      },
    );
    req.on('error', reject);
    req.end(body);
  });
}

async function joinedStudent(hub: HubService, seat: string) {
  const student = await Student.connect(hub.port);
  cleanups.push(() => student.close());
  student.send(joinRequest(hub, student, { seat }));
  await student.next('join.pending');
  const pending = hub.pendingJoins().find((p) => p.seat === String(Number(seat)))!;
  expect(await hub.confirmJoin(pending.pendingId, true)).toEqual({ ok: true });
  const accepted = await student.next('join.accepted');
  return { student, accepted };
}

describe('中枢端到端', () => {
  it('无名册也能开课，云端发现的本班设备自动准入，其他设备仍需确认', async () => {
    const { hub } = await startHub();
    expect(hub.startLesson()).toEqual({ ok: true });
    const student = await Student.connect(hub.port);
    cleanups.push(() => student.close());
    await hub.setRoster({
      school: '一中',
      grade: 'grade7',
      className: '1班',
      students: [
        { seat: '1', name: '甲', deviceId: student.installId },
        { seat: '2', name: '乙' },
      ],
    });
    student.send(joinRequest(hub, student, { seat: '1' }));
    const accepted = await student.next('join.accepted');
    expect(accepted.body.bindingKey).toBeDefined();
    expect(hub.pendingJoins()).toHaveLength(0);
    await joinedStudent(hub, '2');
  });

  it('第一次报座号要老师确认，之后用 bindingProof 自动加入；学生端能核对证书指纹', async () => {
    const { hub } = await startHub();
    await hub.setRoster({
      className: '初二（3）班',
      students: [
        { seat: '1', name: '张三' },
        { seat: '2', name: '李四' },
      ],
    });
    expect(hub.startLesson('一次函数')).toEqual({ ok: true });
    expect(hub.joinLink()).toMatch(/^aiclass-room:\/\/join\?v=1&h=127\.0\.0\.1&p=\d+&l=les_/);

    const { student, accepted } = await joinedStudent(hub, '01');
    expect(student.peerFingerprint).toBe(hub.fingerprint);
    expect(accepted.body).toMatchObject({ binding: 'created', snapshot: { rev: 0, openItems: [] } });
    const bindingKey = accepted.body.bindingKey!;
    await student.close();

    const again = await Student.connect(hub.port);
    cleanups.push(() => again.close());
    Object.assign(again, { installId: student.installId });
    again.send(joinRequest(hub, again, { bindingProof: bindingProof(bindingKey, hub.lesson!.lessonId) }));
    const rejoined = await again.next('join.accepted');
    expect(rejoined.body).toMatchObject({ binding: 'existing', studentRef: accepted.body.studentRef });
    expect(rejoined.body.bindingKey).toBeUndefined();
  });

  it('口令不对、座号不在名册、证明不对都被拒', async () => {
    const { hub } = await startHub();
    await hub.setRoster({ className: '', students: [{ seat: '1', name: '张三' }] });
    hub.startLesson();
    const student = await Student.connect(hub.port);
    cleanups.push(() => student.close());
    student.send({
      ...joinRequest(hub, student, { seat: '1' }),
      body: { ...joinRequest(hub, student, { seat: '1' }).body, joinToken: 'x'.repeat(24) },
    });
    expect((await student.next('join.rejected')).body.reason).toBe('token_invalid');
    const n = student.frames.length;
    student.send(joinRequest(hub, student, { seat: '9' }));
    expect((await student.next('join.rejected', n)).body.reason).toBe('seat_unknown');
    const m = student.frames.length;
    student.send(joinRequest(hub, student, { bindingProof: 'A'.repeat(43) }));
    expect((await student.next('join.rejected', m)).body.reason).toBe('seat_unknown');
  });

  it('发题、提交、重复提交、收卷、揭晓', async () => {
    const { hub } = await startHub();
    await hub.setRoster({ className: '', students: [{ seat: '1', name: '张三' }] });
    hub.startLesson();
    const { student } = await joinedStudent(hub, '1');
    const draft = choiceItem('itm_ignored');
    const { itemId: _ignored, ...item } = draft.item;
    expect(hub.openItems([{ item, key: draft.key }], { allowChange: true, timerMs: 60_000 })).toEqual({ ok: true });
    const opened = await student.next('item.opened');
    expect(opened.rev).toBe(2);
    expect(JSON.stringify(opened.body)).not.toContain('answerLabel');

    const body = {
      itemId: opened.body.item.itemId,
      submissionId: uuid(),
      answer: { kind: 'choice' as const, option: 'b' },
      elapsedMs: 3000,
      createdOffline: false,
    };
    const seq = student.send({ type: 'answer.submit', lessonId: hub.lesson!.lessonId, body });
    const ack = await student.next('answer.ack');
    expect(ack.body.status).toBe('accepted');
    expect(ack.ack).toBe(seq);
    const n = student.frames.length;
    student.send({ type: 'answer.submit', lessonId: hub.lesson!.lessonId, body, seq });
    expect((await student.next('answer.ack', n)).body.status).toBe('duplicate');

    expect(hub.closeItems()).toEqual({ ok: true });
    expect(await hub.reveal(opened.body.item.itemId)).toEqual({ ok: true });
    const revealed = await student.next('item.revealed');
    expect(revealed.body).toMatchObject({ yours: { correct: true }, evidence: 'objective' });
  });

  it('照片上传和取文件都要这条连接的口令', async () => {
    const { hub } = await startHub();
    await hub.setRoster({ className: '', students: [{ seat: '1', name: '张三' }] });
    hub.startLesson();
    const { accepted } = await joinedStudent(hub, '1');
    const token = accepted.body.httpToken!;
    expect((await httpRequest(hub.port, 'POST', '/upload', undefined, PNG)).status).toBe(401);
    expect((await httpRequest(hub.port, 'POST', '/upload', token, Buffer.from('not an image'))).status).toBe(415);
    const uploaded = await httpRequest(hub.port, 'POST', '/upload', token, PNG);
    expect(uploaded.status).toBe(201);
    const { url } = JSON.parse(uploaded.body.toString()) as { url: string };
    expect(url).toMatch(/^\/files\/[0-9a-f]{64}\.png$/);
    expect((await httpRequest(hub.port, 'GET', url, token)).body.equals(PNG)).toBe(true);
    expect((await httpRequest(hub.port, 'GET', url)).status).toBe(401);
    expect((await httpRequest(hub.port, 'GET', `/files/${'0'.repeat(64)}.png`, token)).status).toBe(404);
    expect((await httpRequest(hub.port, 'GET', '/healthz')).status).toBe(200);
  });

  it('抢答：亮起后第一个按下的抢到；到点没人抢自动结束', async () => {
    const { hub } = await startHub();
    await hub.setRoster({
      className: '',
      students: [
        { seat: '1', name: '张三' },
        { seat: '2', name: '李四' },
      ],
    });
    hub.startLesson();
    const a = await joinedStudent(hub, '1');
    const b = await joinedStudent(hub, '2');
    expect(hub.openBuzz(false)).toEqual({ ok: true });
    const opened = await a.student.next('buzz.opened');
    await new Promise((r) => setTimeout(r, 60));
    a.student.send({ type: 'buzz.press', lessonId: hub.lesson!.lessonId, body: { buzzId: opened.body.buzzId } });
    expect((await a.student.next('buzz.closed')).body.result).toBe('won');
    expect((await b.student.next('buzz.closed')).body.result).toBe('lost');

    const n = a.student.frames.length;
    expect(hub.openBuzz(true)).toEqual({ ok: true });
    expect((await a.student.next('buzz.opened', n)).body.eligible).toBe(false);
    expect((await a.student.next('buzz.closed', n)).body.result).toBe('none');
  });

  it('坏帧回 error；没加入就发数据帧回 not_joined', async () => {
    const { hub } = await startHub();
    await hub.setRoster({ className: '', students: [{ seat: '1', name: '张三' }] });
    hub.startLesson();
    const student = await Student.connect(hub.port);
    cleanups.push(() => student.close());
    student.raw('{not json');
    expect((await student.next('error')).body.code).toBe('bad_frame');
    const n = student.frames.length;
    student.send({ type: 'signal.set', lessonId: hub.lesson!.lessonId, body: { signal: 'hand', on: true } });
    expect((await student.next('error', n)).body.code).toBe('not_joined');
  });

  it('运行中的课堂拒绝恢复，重建后恢复截止时间，再开课不继承旧任务', async () => {
    const { hub, root } = await startHub();
    hub.startLesson('闭环');
    const id = hub.lesson!.lessonId;
    hub.setTimer(120000);
    const endsAt = hub.lesson!.timer!.endsAt;
    expect(hub.resumeUnfinished()).toBe(false);
    expect(hub.lesson!.lessonId).toBe(id);
    await hub.close();
    const { hub: restored } = await startHub(root);
    expect(restored.resumeUnfinished()).toBe(true);
    expect(restored.lesson!.timer!.endsAt).toBe(endsAt);
    expect(restored.endLesson().ok).toBe(true);
    expect(restored.startLesson('下一节').ok).toBe(true);
    expect(restored.lesson!.timer).toBeUndefined();
    expect(restored.lesson!.items.size).toBe(0);
    expect(restored.lesson!.lessonId).not.toBe(id);
  });

  it('中枢崩溃后重启：从日志接着上，已收的作答还在，rev 接着往下走', async () => {
    const { hub, root } = await startHub();
    await hub.setRoster({ className: '', students: [{ seat: '1', name: '张三' }] });
    hub.startLesson();
    const { student, accepted } = await joinedStudent(hub, '1');
    const draft = choiceItem('itm_ignored');
    const { itemId: _ignored, ...item } = draft.item;
    hub.openItems([{ item, key: draft.key }], { allowChange: true });
    const opened = await student.next('item.opened');
    student.send({
      type: 'answer.submit',
      lessonId: hub.lesson!.lessonId,
      body: {
        itemId: opened.body.item.itemId,
        submissionId: uuid(),
        answer: { kind: 'choice', option: 'a' },
        elapsedMs: 1,
        createdOffline: false,
      },
    });
    await student.next('answer.ack');
    const revBefore = hub.revOf(accepted.body.studentRef);
    await student.close();
    await hub.close();

    const restarted = await HubService.start({
      paths: { root },
      box: plainSecretBox,
      validator,
      port: 0,
      host: '127.0.0.1',
      selfCheck: true,
    });
    cleanups.push(() => restarted.close());
    expect(restarted.resumeUnfinished()).toBe(true);
    expect(restarted.revOf(accepted.body.studentRef)).toBe(revBefore);
    expect(restarted.lesson!.items.get(opened.body.item.itemId)!.submissions.size).toBe(1);
    expect(restarted.closeItems()).toEqual({ ok: true });
  });
});

it('独立云中枢经教师接口开课，持久化作答后确认并在重启后判分', async () => {
  const root = mkdtempSync(join(tmpdir(), 'aiclass-cloud-'));
  cleanups.push(() => rmSync(root, { recursive: true, force: true }));
  const options = {
    root,
    origin: 'https://classroom.example.test',
    teacherToken: 'T'.repeat(40),
    storageKey: Buffer.alloc(32, 1),
    port: 0,
  };
  let hub = await startCloudClassroom(options);
  cleanups.push(() => hub.close());
  const endpoint = () => `http://127.0.0.1:${hub.port}/classroom/v1/teacher`;
  const headers = { authorization: `Bearer ${options.teacherToken}`, 'content-type': 'application/json' };
  const command = async (body: Record<string, unknown>) =>
    fetch(endpoint(), { method: 'POST', headers, body: JSON.stringify(body) });
  expect((await fetch(endpoint())).status).toBe(401);
  expect((await command({ c: 'app.quit' })).status).toBe(400);
  const migrate = (kind: string, value: unknown) =>
    fetch(`${endpoint()}?import=${kind}`, { method: 'POST', headers, body: JSON.stringify(value) });
  const roster = { className: '演练班', students: [{ seat: '1', name: '云端学生' }] };
  expect((await migrate('roster', roster)).status).toBe(200);
  expect((await migrate('roster', roster)).status).toBe(200);
  expect((await migrate('roster', { ...roster, className: '覆写' })).status).toBe(409);
  expect((await command({ c: 'lesson.start', title: '云端练习' })).status).toBe(200);
  const state = (await (await fetch(endpoint(), { headers })).json()) as { view: { lesson: { joinLink: string } } };
  const invite = new URL(state.view.lesson.joinLink);
  expect(invite.searchParams.get('v')).toBe('2');
  expect(invite.searchParams.get('o')).toBe(options.origin);
  const lessonId = invite.searchParams.get('l')!;
  const student = await Student.connect(hub.port, true);
  cleanups.push(() => student.close());
  student.send({ ...joinRequest(hub, student, { seat: '1' }), lessonId });
  await student.next('join.pending');
  expect((await command({ c: 'join.confirm', pendingId: hub.pendingJoins()[0]!.pendingId, accept: true })).status).toBe(
    200,
  );
  const joined = await student.next('join.accepted');
  const { item, key } = choiceItem('unused');
  const draft = {
    kind: item.kind,
    source: item.source,
    problemId: item.problem.id,
    problemType: item.problem.type,
    stem: item.problem.stem,
    options: item.problem.options,
    figureUrls: [],
    kp: item.kp,
    difficulty: item.difficulty,
    aiGenerated: item.aiGenerated,
    key,
  };
  const folder = {
    id: 'original-folder',
    name: '本机练习',
    revision: 3,
    updatedAt: 1,
    drafts: [draft],
    allowChange: true,
    timerSeconds: null,
  };
  expect((await migrate('prepared', folder)).status).toBe(200);
  expect((await migrate('prepared', folder)).status).toBe(200);
  expect((await migrate('prepared', { ...folder, name: '覆写' })).status).toBe(409);
  expect((await command({ c: 'prepared.publish', folderId: folder.id })).status).toBe(200);
  const opened = await student.next('item.opened');
  expect(JSON.stringify(opened)).not.toContain('answerLabel');
  const itemId = opened.body.item.itemId;
  const submissionId = uuid();
  student.send({
    type: 'answer.submit',
    lessonId,
    body: { itemId, submissionId, answer: { kind: 'choice', option: 'b' }, elapsedMs: 1, createdOffline: false },
  });
  expect((await student.next('answer.ack')).body.status).toBe('accepted');
  expect(readFileSync(join(root, 'lessons', lessonId, 'events.jsonl'), 'utf8')).toContain(submissionId);
  await student.close();
  await hub.close();
  hub = await startCloudClassroom(options);
  expect(hub.lesson?.lessonId).toBe(lessonId);
  const recovered = await (await fetch(`${endpoint()}?view`, { headers })).json();
  expect(recovered).toMatchObject({
    prepared: { id: folder.id, name: folder.name, revision: 3 },
    view: { preparation: { folders: [{ id: folder.id, count: 1 }] }, roster },
  });
  const restored = await Student.connect(hub.port, true);
  cleanups.push(() => restored.close());
  restored.send(joinRequest(hub, student, { bindingProof: bindingProof(joined.body.bindingKey!, lessonId) }));
  await restored.next('join.accepted');
  restored.send({
    type: 'answer.submit',
    lessonId,
    body: { itemId, submissionId, answer: { kind: 'choice', option: 'b' }, elapsedMs: 1, createdOffline: false },
  });
  expect((await restored.next('answer.ack')).body.status).toBe('duplicate');
  expect((await command({ c: 'items.close' })).status).toBe(200);
  expect((await command({ c: 'item.reveal', itemId, countLate: [] })).status).toBe(200);
  const report = (await (await fetch(endpoint(), { headers })).json()) as { report: object };
  expect(report.report).toMatchObject({ joined: 1, title: '云端练习' });
  expect(hub.lesson!.items.get(itemId)!.verdicts?.get(joined.body.studentRef)).toBe(true);
});
