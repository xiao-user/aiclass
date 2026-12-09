import { createCipheriv, createDecipheriv, createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { mkdir } from 'node:fs/promises';
import type { ServerResponse } from 'node:http';
import { parseCommand, type BoardCommand, type CommandResult } from '../../shared/commands';
import type { PreparedSet } from '../../shared/prepared';
import { planRosterAddition } from '../../shared/roster-input';
import { ExerciseArchiveSync } from '../gateway/exercise-archive';
import type { GatewaySettings } from '../gateway/client';
import { PreparedStore, parsePreparedFolder } from '../board/prepared-store';
import { SerialQueue } from '../serial-queue';
import { toItemDraft } from './item-draft';
import { readBody } from './net/server';
import { ProtocolValidator } from './protocol-validator';
import { HubService } from './service';
import { StudentWorkFeed } from './student-work';
import { CloudScreen } from './cloud-screen';
import { sniffImage } from './store/file-store';
import { validateRoster, type Roster } from './store/roster';
import type { SecretBox } from './store/secure-file';
import { buildBoardView, buildReport } from './view-model';

interface CloudOptions {
  readonly root: string;
  readonly origin: string;
  readonly teacherToken: string;
  readonly storageKey: Buffer;
  readonly port: number;
  readonly host?: string;
  readonly archiveGateway?: GatewaySettings;
}

const MAX_COMMAND_BYTES = 1024 * 1024;
const MAX_IMPORT_BYTES = 8 * 1024 * 1024;
export const MAX_TEACHER_FIGURE_BYTES = 32 * 1024 * 1024;
const digest = (value: string) => createHash('sha256').update(value).digest();

function cloudSecretBox(key: Buffer): SecretBox {
  return {
    encrypt(plain) {
      const iv = randomBytes(12);
      const cipher = createCipheriv('aes-256-gcm', key, iv);
      const encrypted = Buffer.concat([cipher.update(plain, 'utf8'), cipher.final()]);
      return Promise.resolve(Buffer.concat([iv, cipher.getAuthTag(), encrypted]));
    },
    decrypt(data) {
      const decipher = createDecipheriv('aes-256-gcm', key, data.subarray(0, 12));
      decipher.setAuthTag(data.subarray(12, 28));
      const plain = Buffer.concat([decipher.update(data.subarray(28)), decipher.final()]);
      return Promise.resolve({ result: plain.toString('utf8'), shouldReEncrypt: false });
    },
  };
}

function send(response: ServerResponse, status: number, value: unknown): void {
  response
    .writeHead(status, {
      'content-type': 'application/json',
      'cache-control': 'no-store',
      'x-content-type-options': 'nosniff',
    })
    .end(JSON.stringify(value));
}

async function validatePrepared(
  hub: HubService,
  validator: ProtocolValidator,
  value: PreparedSet,
): Promise<string | undefined> {
  for (const input of value.drafts) {
    const draft = toItemDraft(input);
    if (
      validator.checkDefinition('ItemPublic', { ...draft.item, itemId: 'itm_prepared' }) !== undefined ||
      validator.checkDefinition('AnswerKey', input.key) !== undefined
    )
      return '题目或答案格式有误';
  }
  for (const url of new Set(value.drafts.flatMap((draft) => draft.figureUrls))) {
    if (!(await hub.files.hasAsync(url))) return 'figure_unavailable';
  }
  return undefined;
}

function migrationRoster(value: unknown): Roster | undefined {
  if (!value || typeof value !== 'object') return;
  const data = value as Record<string, unknown>;
  const { className, school, grade, students } = data;
  if (
    typeof className !== 'string' ||
    className.length > 80 ||
    (school !== undefined && (typeof school !== 'string' || school.length > 80)) ||
    (grade !== undefined && (typeof grade !== 'string' || grade.length > 32)) ||
    !Array.isArray(students) ||
    students.length > 100
  )
    return;
  const entries = [];
  for (const item of students as unknown[]) {
    if (!item || typeof item !== 'object') return;
    const { seat, name } = item as Record<string, unknown>;
    if (typeof seat !== 'string' || typeof name !== 'string') return;
    entries.push({ seat, name });
  }
  const roster = {
    className,
    ...(school === undefined ? {} : { school }),
    ...(grade === undefined ? {} : { grade }),
    students: entries.sort((a, b) => Number(a.seat) - Number(b.seat)),
  };
  return validateRoster(roster) ? undefined : roster;
}

async function importLocal(
  hub: HubService,
  prepared: PreparedStore,
  validator: ProtocolValidator,
  kind: string,
  value: unknown,
): Promise<CommandResult> {
  try {
    if (kind === 'prepared') {
      const folder = parsePreparedFolder(value);
      if (!folder) return { ok: false, error: '本机题组格式无效' };
      const error = await validatePrepared(hub, validator, folder);
      if (error) return { ok: false, error };
      await prepared.importFolder(folder);
    } else {
      const roster = migrationRoster(value);
      if (!roster) return { ok: false, error: '本机名册格式无效' };
      await hub.setRoster((current) => {
        if (JSON.stringify(migrationRoster(current)) === JSON.stringify(roster)) return;
        if (
          current.students.length ||
          current.className ||
          current.school ||
          current.grade ||
          hub.lesson?.ended === false
        )
          throw new Error('云端已有名册或正在上课，已保留云端名册');
        return roster;
      });
    }
    return { ok: true };
  } catch (error) {
    return { ok: false, error: error instanceof Error ? error.message : '导入失败' };
  }
}

async function execute(
  hub: HubService,
  prepared: PreparedStore,
  validator: ProtocolValidator,
  command: BoardCommand,
): Promise<CommandResult | undefined> {
  switch (command.c) {
    case 'prepared.create':
    case 'prepared.select':
    case 'prepared.rename':
    case 'prepared.delete':
    case 'prepared.save':
    case 'prepared.publish': {
      try {
        if (command.c === 'prepared.create')
          await prepared.create(command.name, {
            ...(command.module ? { module: command.module } : {}),
            ...(command.subject ? { subject: command.subject } : {}),
          });
        else if (command.c === 'prepared.select') await prepared.select(command.folderId);
        else if (command.c === 'prepared.rename') await prepared.rename(command.folderId, command.name);
        else if (command.c === 'prepared.delete') await prepared.delete(command.folderId);
        else if (command.c === 'prepared.save') {
          if (command.folderId === undefined || command.revision === undefined)
            return { ok: false, error: '请刷新题组后再保存' };
          const error = await validatePrepared(hub, validator, command.value);
          if (error) return { ok: false, error };
          await prepared.save(command.value, command.folderId, command.revision);
        } else {
          const folder = prepared.folder(command.folderId);
          const drafts = command.problemIds
            ? folder.drafts.filter((draft) => command.problemIds!.includes(draft.problemId))
            : folder.drafts;
          if (!drafts.length) return { ok: false, error: '请先添加题目' };
          if (command.startLesson && hub.lesson?.ended !== false) {
            const started = hub.startLesson();
            if (!started.ok) return started;
          }
          return hub.openItems(drafts.map(toItemDraft), {
            exerciseTitle: folder.name,
            allowChange: folder.allowChange,
            ...(folder.timerSeconds === null ? {} : { timerMs: folder.timerSeconds * 1000 }),
          });
        }
        return { ok: true };
      } catch (error) {
        return { ok: false, error: error instanceof Error ? error.message : '备课操作失败' };
      }
    }
    case 'roster.set': {
      const roster = hub.classStore.roster;
      const addition = planRosterAddition(command.text, roster.students);
      if ('error' in addition) return { ok: false, error: addition.error };
      await hub.setRoster({
        ...roster,
        className: command.className ?? roster.className,
        students: [...roster.students, ...addition.students].sort((a, b) => Number(a.seat) - Number(b.seat)),
      });
      return { ok: true };
    }
    case 'lesson.start':
      return hub.startLesson(command.title);
    case 'lesson.end':
      return hub.endLesson();
    case 'join.confirm':
      return hub.confirmJoin(command.pendingId, command.accept);
    case 'items.open':
      for (const url of new Set(command.drafts.flatMap((draft) => draft.figureUrls))) {
        if (!(await hub.files.hasAsync(url))) return { ok: false, error: 'figure_unavailable' };
      }
      return hub.openItems(command.drafts.map(toItemDraft), {
        ...(command.exerciseTitle === undefined ? {} : { exerciseTitle: command.exerciseTitle }),
        allowChange: command.allowChange,
        ...(command.timerSeconds === null ? {} : { timerMs: command.timerSeconds * 1000 }),
      });
    case 'items.close':
      return hub.closeItems();
    case 'item.reveal':
      return hub.reveal(command.itemId, command.countLate);
    case 'item.correct':
      return hub.correct(command.itemId, command.key);
    case 'item.void':
      return hub.voidItem(command.itemId, command.reason);
    case 'focus.set':
      return hub.setFocus(command.mode, command.message ?? undefined);
    case 'timer.set':
      return hub.setTimer(command.seconds === null ? null : command.seconds * 1000, command.label ?? undefined);
    case 'pick':
      return hub.pickRandom(command.fromHands);
    case 'buzz.open':
      return hub.openBuzz(command.excludeWinners);
    case 'buzz.cancel':
      return hub.cancelBuzz();
    case 'share.start':
      return hub.startShare(command.refs, command.anonymous);
    case 'share.stop':
      return hub.stopShare();
    case 'practice.suggest':
      return hub.suggestPractice(command.kp);
    default:
      return undefined;
  }
}

export async function startCloudClassroom(options: CloudOptions): Promise<HubService> {
  const origin = new URL(options.origin);
  if (
    origin.protocol !== 'https:' ||
    origin.username !== '' ||
    origin.password !== '' ||
    origin.pathname !== '/' ||
    origin.search !== '' ||
    origin.hash !== ''
  )
    throw new Error('AICLASS_CLASSROOM_ORIGIN must be an HTTPS origin');
  if (!/^[A-Za-z0-9_-]{32,128}$/.test(options.teacherToken) || options.storageKey.length !== 32)
    throw new Error('cloud classroom requires a teacher token and a 32-byte storage key');
  await mkdir(options.root, { recursive: true, mode: 0o700 });
  const box = cloudSecretBox(options.storageKey);
  const prepared = await PreparedStore.open(options.root, box, true);
  const validator = new ProtocolValidator();
  const authorization = digest(`Bearer ${options.teacherToken}`);
  const commands = new SerialQueue();
  const work = new StudentWorkFeed();
  const screen = new CloudScreen();
  const subscribers = new Set<ServerResponse>();
  let changeSeq = 0;
  const notifySubscribers = () => {
    changeSeq += 1;
    const payload = `data: {"seq":${changeSeq}}\n\n`;
    for (const subscriber of subscribers) {
      if (subscriber.writableEnded || subscriber.destroyed) {
        subscribers.delete(subscriber);
        continue;
      }
      try {
        subscriber.write(payload);
      } catch {
        subscribers.delete(subscriber);
      }
    }
  };
  const keepalive = setInterval(() => {
    for (const subscriber of subscribers) {
      if (subscriber.writableEnded || subscriber.destroyed) {
        subscribers.delete(subscriber);
        continue;
      }
      try {
        subscriber.write(': keepalive\n\n');
      } catch {
        subscribers.delete(subscriber);
      }
    }
  }, 25_000);
  keepalive.unref();
  let hub: HubService | undefined;
  let archive: ExerciseArchiveSync | undefined;
  const server = await HubService.start({
    paths: { root: options.root },
    box,
    validator,
    publicOrigin: origin,
    port: options.port,
    ...(options.host === undefined ? {} : { host: options.host }),
    onChange: () => {
      if (!hub) return;
      work.sync(hub);
      screen.sync(hub);
      notifySubscribers();
      if (!archive) return;
      archive.observe(hub.lesson, hub.classStore.roster);
      if (hub.lesson?.ended) archive.sync();
    },
    onViewFrame: (ref, body) => {
      if (hub) work.push(hub, ref, body);
    },
    projectionFile: (url) => screen.file(url),
    onClose: async () => {
      clearInterval(keepalive);
      for (const subscriber of subscribers) {
        if (!subscriber.writableEnded && !subscriber.destroyed) subscriber.end();
      }
      subscribers.clear();
      await commands.drain();
      work.clear();
      screen.clear();
      await archive?.close();
    },
    teacherRequest: async (request, response) => {
      if (!timingSafeEqual(digest(request.headers.authorization ?? ''), authorization)) {
        return send(response, 401, { error: 'unauthorized' });
      }
      const current = hub;
      if (current === undefined) return send(response, 503, { error: 'starting' });
      const query = new URL(request.url ?? '/', origin).searchParams;
      if (query.has('screen')) {
        const applied = await screen.handle(current, request, query);
        return send(response, applied.ok ? 200 : 409, applied);
      }
      const ticket = query.get('work');
      if (ticket !== null && !/^[a-f0-9-]{36}$/.test(ticket)) return send(response, 400, { error: 'bad_view' });
      if (request.method === 'GET' && ticket !== null) {
        const after = Number(query.get('after') ?? '0');
        if (!Number.isSafeInteger(after) || after < 0) return send(response, 400, { error: 'bad_view' });
        return work.poll(current, ticket, after, response, (status, value) =>
          status === 204
            ? response.writeHead(204, { 'cache-control': 'no-store' }).end()
            : send(response, status, value),
        );
      }
      if (request.method === 'PUT') {
        const bytes = await readBody(request, MAX_TEACHER_FIGURE_BYTES);
        if (bytes === 'too_large') return send(response, 413, { error: 'body_too_large' });
        const extension = sniffImage(bytes);
        if (!extension) return send(response, 415, { error: 'bad_image' });
        return send(response, 201, { url: await current.files.putAsync(bytes, extension) });
      }
      if (request.method === 'GET') {
        if (query.has('events')) {
          if (subscribers.size >= 16) return send(response, 429, { error: 'too_many_streams' });
          response.writeHead(200, {
            'content-type': 'text/event-stream; charset=utf-8',
            'cache-control': 'no-store',
            'x-accel-buffering': 'no',
            'x-content-type-options': 'nosniff',
          });
          response.flushHeaders();
          response.write(`: connected\ndata: {"seq":${changeSeq}}\n\n`);
          subscribers.add(response);
          const detach = () => subscribers.delete(response);
          request.on('close', detach);
          response.on('close', detach);
          response.on('error', detach);
          return;
        }
        const figure = query.get('figure');
        if (figure !== null) {
          const file = await current.files.getAsync(figure);
          if (!file) return send(response, 404, { error: 'figure_unavailable' });
          response
            .writeHead(200, {
              'content-type': file.mime,
              'cache-control': 'no-store',
              'x-content-type-options': 'nosniff',
            })
            .end(file.bytes);
          return;
        }
        if (query.has('report')) return send(response, 200, buildReport(current));
        const captureId = query.get('captureFolder');
        const active = prepared.active;
        const capture = prepared.index.folders.find((folder) => folder.id === captureId);
        const view = {
          ...buildBoardView(current, Date.now(), false),
          hub: { port: 0, addresses: [], fingerprint: '' },
          preparation: prepared.index,
        };
        return send(response, 200, {
          view,
          migrationVersion: 1,
          ...(query.get('preparedRevision') === `${active.id}:${active.revision}` ? {} : { prepared: active }),
          ...(capture && capture.id !== active.id && query.get('captureRevision') !== String(capture.revision)
            ? { capturePrepared: prepared.folder(capture.id) }
            : {}),
          ...(query.has('view') ? {} : { report: buildReport(current) }),
        });
      }
      if (request.method !== 'POST') return send(response, 405, { error: 'method_not_allowed' });
      const migration = query.get('import');
      if (migration !== null && migration !== 'prepared' && migration !== 'roster')
        return send(response, 400, { error: 'bad_command' });
      const bytes = await readBody(request, migration === null ? MAX_COMMAND_BYTES : MAX_IMPORT_BYTES);
      if (bytes === 'too_large') return send(response, 413, { error: 'body_too_large' });
      let input: unknown;
      try {
        input = JSON.parse(bytes.toString('utf8'));
      } catch {
        return send(response, 400, { error: 'bad_command' });
      }
      if (migration !== null) {
        const result = await commands.run(() => importLocal(current, prepared, validator, migration, input));
        if (result.ok) notifySubscribers();
        return send(response, result.ok ? 200 : 409, result);
      }
      const command = parseCommand(input);
      if (command === undefined) return send(response, 400, { error: 'bad_command' });
      if (ticket !== null) {
        if (command.c === 'view.start') {
          const applied = await commands.run(() => work.start(current, query.get('lesson'), ticket, command.ref));
          return send(response, applied.ok ? 200 : 409, applied);
        }
        if (command.c === 'view.stop') {
          await commands.run(() => work.stop(current, ticket));
          return send(response, 200, { ok: true });
        }
        return send(response, 400, { error: 'bad_command' });
      }
      const result = await commands.run(() => execute(current, prepared, validator, command));
      if (result === undefined) return send(response, 400, { error: 'bad_command' });
      if (result.ok) notifySubscribers();
      send(response, result.ok ? 200 : 409, result);
    },
  });
  try {
    hub = server;
    if (options.archiveGateway) {
      archive = new ExerciseArchiveSync(options.root, box, hub.files, () => options.archiveGateway);
    }
    server.resumeUnfinished();
    if (server.lesson?.views.size) server.stopView();
    return server;
  } catch (error) {
    await server.close();
    throw error;
  }
}
