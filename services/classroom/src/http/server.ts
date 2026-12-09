import { randomInt, randomUUID } from 'node:crypto';
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import type { AddressInfo } from 'node:net';
import { WebSocketServer } from 'ws';
import type { ServiceConfig } from '../config.js';
import { MediaStorage } from '../crypto/cos.js';
import { generateOpaqueToken, hashOpaqueToken, hashPassword, signJwt, verifyJwt, verifyPassword } from '../crypto/jwt.js';
import { issueTrtcCredentials } from '../crypto/trtc.js';
import type { ClassroomRepository } from '../db/repository.js';
import type {
  JwtClaims,
  PracticeModule,
  PreparedDraft,
  PreparedFolderRecord,
  PublicUser,
  UserRecord,
} from '../domain/types.js';
import { RealtimeClassroomHub } from '../realtime/hub.js';

const MAX_JSON_BYTES = 1024 * 1024;
const MAX_MEDIA_BYTES = 16 * 1024 * 1024;

interface RateEntry {
  tokens: number;
  lastMs: number;
}

interface DeviceLoginEntry {
  readonly deviceCode: string;
  readonly userCode: string;
  readonly expiresAt: number;
  approvedUserId: string | null;
}

function toPublicUser(user: UserRecord): PublicUser {
  return {
    id: user.id,
    username: user.username,
    displayName: user.displayName,
    role: user.role,
    schoolId: user.schoolId,
  };
}

function readBody(request: IncomingMessage, limit: number): Promise<Buffer | 'too_large'> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    request.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size <= limit) chunks.push(chunk);
      else chunks.length = 0;
    });
    request.on('end', () => resolve(size > limit ? 'too_large' : Buffer.concat(chunks)));
    request.on('error', reject);
  });
}

function json(response: ServerResponse, status: number, body: unknown): void {
  response
    .writeHead(status, {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
      'x-content-type-options': 'nosniff',
    })
    .end(JSON.stringify(body));
}

function clientIp(request: IncomingMessage): string {
  const fwd = request.headers['x-forwarded-for'];
  if (typeof fwd === 'string' && fwd.trim()) {
    return fwd.split(',')[0]!.trim();
  }
  return request.socket.remoteAddress ?? 'unknown';
}

export interface ClassroomServerHandle {
  readonly server: Server;
  readonly port: number;
  readonly hub: RealtimeClassroomHub;
  readonly repo: ClassroomRepository;
  readonly media: MediaStorage;
  close(): Promise<void>;
}

export async function startClassroomServer(
  config: ServiceConfig,
  repo: ClassroomRepository,
): Promise<ClassroomServerHandle> {
  await repo.init();
  if (config.bootstrapTeacherUsername && config.bootstrapTeacherPassword) {
    const existing = await repo.findUserByUsername(config.bootstrapTeacherUsername);
    if (!existing) {
      await repo.createUser({
        id: `usr_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
        username: config.bootstrapTeacherUsername,
        displayName: config.bootstrapTeacherName || '主讲教师',
        role: 'teacher',
        schoolId: 'school_default',
        passwordHash: hashPassword(config.bootstrapTeacherPassword),
        createdAt: Date.now(),
      });
    }
  }

  const media = new MediaStorage({
    ...(config.cos ? { cos: config.cos } : {}),
    publicOrigin: config.publicOrigin,
    localDir: `${config.dataDir}/media`,
  });
  const hub = new RealtimeClassroomHub(repo);
  const wss = new WebSocketServer({ noServer: true, maxPayload: 1024 * 1024 });
  const rateBuckets = new Map<string, RateEntry>();
  const deviceLogins = new Map<string, DeviceLoginEntry>();
  const deviceByUserCode = new Map<string, DeviceLoginEntry>();

  const allowRate = (key: string, burst: number, refillPerSec: number): boolean => {
    const now = Date.now();
    let entry = rateBuckets.get(key);
    if (!entry) {
      if (rateBuckets.size > 4096) rateBuckets.clear();
      entry = { tokens: burst, lastMs: now };
      rateBuckets.set(key, entry);
    }
    const elapsed = Math.max(0, (now - entry.lastMs) / 1000);
    entry.tokens = Math.min(burst, entry.tokens + elapsed * refillPerSec);
    entry.lastMs = now;
    if (entry.tokens < 1) return false;
    entry.tokens -= 1;
    return true;
  };

  const issueTokensForUser = async (user: UserRecord) => {
    const classIds =
      user.role === 'student'
        ? await repo.listClassIdsForStudent(user.id)
        : (await repo.listClassesForTeacher(user.id)).map((c) => c.id);
    const accessToken = signJwt(
      {
        sub: user.id,
        username: user.username,
        name: user.displayName,
        role: user.role,
        schoolId: user.schoolId,
        classIds,
      },
      config.jwtSecret,
      config.accessTokenTtlSeconds,
    );
    const refreshToken = generateOpaqueToken(32);
    await repo.saveRefreshToken(
      hashOpaqueToken(refreshToken),
      user.id,
      Date.now() + config.refreshTokenTtlSeconds * 1000,
    );
    return {
      accessToken,
      refreshToken,
      expiresIn: config.accessTokenTtlSeconds,
      user: toPublicUser(user),
      classIds,
    };
  };

  const authenticate = (request: IncomingMessage): JwtClaims | undefined => {
    const auth = request.headers.authorization ?? '';
    if (!auth.startsWith('Bearer ')) return undefined;
    return verifyJwt(auth.slice(7).trim(), config.jwtSecret);
  };

  const parseJsonBody = async (request: IncomingMessage, response: ServerResponse): Promise<Record<string, unknown> | null> => {
    const raw = await readBody(request, MAX_JSON_BYTES);
    if (raw === 'too_large') {
      json(response, 413, { error: 'body_too_large' });
      return null;
    }
    try {
      const parsed = JSON.parse(raw.toString('utf8')) as unknown;
      if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
        json(response, 400, { error: 'invalid_json' });
        return null;
      }
      return parsed as Record<string, unknown>;
    } catch {
      json(response, 400, { error: 'invalid_json' });
      return null;
    }
  };

  const server = createServer((request, response) => {
    void handleHttp(request, response).catch(() => {
      if (!response.headersSent) json(response, 500, { error: 'internal_error' });
    });
  });

  server.on('upgrade', (request, socket, head) => {
    const url = new URL(request.url ?? '/', 'http://localhost');
    if (url.pathname !== '/v2/ws') {
      socket.end('HTTP/1.1 404 Not Found\r\n\r\n');
      return;
    }
    wss.handleUpgrade(request, socket, head, (ws) => {
      const authTimeout = setTimeout(() => {
        ws.close(4001, 'auth_timeout');
      }, 10_000);
      ws.once('message', (raw, isBinary) => {
        clearTimeout(authTimeout);
        if (isBinary) {
          ws.close(4002, 'bad_auth_frame');
          return;
        }
        try {
          const frame = JSON.parse(raw.toString('utf8')) as {
            type?: unknown;
            token?: unknown;
            roomId?: unknown;
            afterSeq?: unknown;
            seat?: unknown;
          };
          if (frame.type !== 'auth' || typeof frame.token !== 'string' || typeof frame.roomId !== 'string') {
            ws.close(4001, 'unauthorized');
            return;
          }
          const claims = verifyJwt(frame.token, config.jwtSecret);
          if (!claims) {
            ws.close(4001, 'invalid_token');
            return;
          }
          const afterSeq = typeof frame.afterSeq === 'number' ? frame.afterSeq : undefined;
          const seat = typeof frame.seat === 'string' ? frame.seat.trim().slice(0, 16) : undefined;
          void hub.attachSocket(ws, claims, frame.roomId, afterSeq, seat);
        } catch {
          ws.close(4002, 'bad_auth_frame');
        }
      });
    });
  });

  async function handleHttp(request: IncomingMessage, response: ServerResponse): Promise<void> {
    const url = new URL(request.url ?? '/', config.publicOrigin);
    const path = url.pathname;
    const method = request.method ?? 'GET';

    if (method === 'GET' && (path === '/healthz' || path === '/v2/healthz')) {
      return json(response, 200, {
        status: 'ok',
        version: '2.0.0',
        storage: config.databaseUrl ? 'postgres' : 'memory',
        cos: media.isCosEnabled,
        trtc: config.trtc !== undefined,
        liveRooms: hub.liveRoomCount,
      });
    }

    if (method === 'POST' && path === '/v2/auth/register') {
      if (!allowRate(`reg:${clientIp(request)}`, 20, 0.5)) return json(response, 429, { error: 'rate_limited' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const username = String(body['username'] ?? '').trim().toLowerCase();
      const password = String(body['password'] ?? '');
      const displayName = String(body['displayName'] ?? username).trim().slice(0, 40);
      const role = body['role'] === 'teacher' ? 'teacher' : 'student';
      const schoolId = String(body['schoolId'] ?? 'school_default').trim().slice(0, 40);
      if (!/^[a-z0-9_.-]{3,32}$/.test(username) || password.length < 6) {
        return json(response, 400, { error: 'invalid_credentials_format' });
      }
      try {
        const user = await repo.createUser({
          id: `usr_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
          username,
          displayName: displayName || username,
          role,
          schoolId,
          passwordHash: hashPassword(password),
          createdAt: Date.now(),
        });
        return json(response, 201, await issueTokensForUser(user));
      } catch {
        return json(response, 409, { error: 'username_exists' });
      }
    }

    if (method === 'POST' && path === '/v2/auth/login') {
      if (!allowRate(`login:${clientIp(request)}`, 15, 0.25)) return json(response, 429, { error: 'rate_limited' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const username = String(body['username'] ?? '').trim().toLowerCase();
      const password = String(body['password'] ?? '');
      const user = await repo.findUserByUsername(username);
      if (!user || !verifyPassword(password, user.passwordHash)) {
        return json(response, 401, { error: 'invalid_credentials' });
      }
      return json(response, 200, await issueTokensForUser(user));
    }

    if (method === 'POST' && path === '/v2/auth/refresh') {
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const raw = String(body['refreshToken'] ?? '');
      if (!raw) return json(response, 400, { error: 'missing_refresh_token' });
      const userId = await repo.consumeRefreshToken(hashOpaqueToken(raw), Date.now());
      if (!userId) return json(response, 401, { error: 'invalid_refresh_token' });
      const user = await repo.findUserById(userId);
      if (!user) return json(response, 401, { error: 'user_not_found' });
      return json(response, 200, await issueTokensForUser(user));
    }

    if (method === 'POST' && path === '/v2/auth/logout') {
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const raw = String(body['refreshToken'] ?? '');
      if (raw) await repo.revokeRefreshToken(hashOpaqueToken(raw));
      return json(response, 200, { ok: true });
    }

    if (method === 'POST' && path === '/v2/auth/device-code') {
      if (!allowRate(`dev:${clientIp(request)}`, 10, 0.2)) return json(response, 429, { error: 'rate_limited' });
      const deviceCode = generateOpaqueToken(24);
      const userCode = String(randomInt(100000, 1000000));
      const entry: DeviceLoginEntry = {
        deviceCode,
        userCode,
        expiresAt: Date.now() + 5 * 60 * 1000,
        approvedUserId: null,
      };
      deviceLogins.set(deviceCode, entry);
      deviceByUserCode.set(userCode, entry);
      return json(response, 200, {
        deviceCode,
        userCode,
        expiresAt: entry.expiresAt,
      });
    }

    if (method === 'GET' && path === '/v2/auth/device-poll') {
      const deviceCode = url.searchParams.get('deviceCode') ?? '';
      const entry = deviceLogins.get(deviceCode);
      if (!entry || entry.expiresAt <= Date.now()) {
        deviceLogins.delete(deviceCode);
        return json(response, 404, { status: 'expired' });
      }
      if (!entry.approvedUserId) {
        return json(response, 200, { status: 'pending' });
      }
      const user = await repo.findUserById(entry.approvedUserId);
      deviceLogins.delete(deviceCode);
      deviceByUserCode.delete(entry.userCode);
      if (!user) return json(response, 404, { status: 'expired' });
      return json(response, 200, {
        status: 'approved',
        ...(await issueTokensForUser(user)),
      });
    }

    if (method === 'POST' && path === '/v2/rooms/resolve-code') {
      if (!allowRate(`resolve:${clientIp(request)}`, 12, 0.2)) return json(response, 429, { error: 'rate_limited' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const code = String(body['code'] ?? '').replace(/\s+/g, '');
      if (!/^\d{6}$/.test(code)) return json(response, 400, { error: 'bad_code' });
      const room = await repo.findLiveRoomByCode(code);
      if (!room) return json(response, 404, { error: 'code_not_found' });
      const cls = await repo.getClassById(room.classId);

      let guestToken: string | undefined;
      const existingClaims = authenticate(request);
      if (!existingClaims) {
        const rawInstall = String(body['installId'] ?? '').trim();
        const seat = String(body['seat'] ?? '').trim().slice(0, 12);
        const rawName = String(body['displayName'] ?? '').trim().slice(0, 32);
        if (/^[A-Za-z0-9_-]{8,64}$/.test(rawInstall)) {
          const uname = `pad_${hashOpaqueToken(rawInstall).slice(0, 16)}`;
          let guest = await repo.findUserByUsername(uname);
          if (!guest) {
            guest = await repo.createUser({
              id: `usr_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
              username: uname,
              displayName: rawName || (seat ? `${seat}号同学` : '课堂学生'),
              role: 'student',
              schoolId: cls?.schoolId ?? 'school_default',
              passwordHash: hashPassword(generateOpaqueToken(16)),
              createdAt: Date.now(),
            });
          }
          guestToken = signJwt(
            {
              sub: guest.id,
              username: guest.username,
              name: rawName || guest.displayName,
              role: 'student',
              schoolId: guest.schoolId,
              classIds: [room.classId],
              ...(seat ? { seat } : {}),
            },
            config.jwtSecret,
            config.accessTokenTtlSeconds * 4,
          );
        }
      }

      return json(response, 200, {
        roomId: room.id,
        classId: room.classId,
        className: cls?.name ?? '课堂',
        title: room.title,
        joinCode: room.joinCode,
        autoAdmit: room.autoAdmit,
        wsUrl: `${config.publicOrigin.replace(/^http/, 'ws')}/v2/ws`,
        ...(guestToken ? { accessToken: guestToken } : {}),
      });
    }

    if (method === 'GET' && path.startsWith('/v2/media/object/')) {
      const key = decodeURIComponent(path.slice('/v2/media/object/'.length));
      const file = await media.getLocal(key);
      if (!file) return json(response, 404, { error: 'not_found' });
      response
        .writeHead(200, {
          'content-type': file.mime,
          'cache-control': 'private, max-age=86400',
          'x-content-type-options': 'nosniff',
        })
        .end(file.bytes);
      return;
    }

    const claims = authenticate(request);
    if (!claims) return json(response, 401, { error: 'unauthorized' });

    if (method === 'GET' && path === '/v2/auth/me') {
      const user = await repo.findUserById(claims.sub);
      if (!user) return json(response, 401, { error: 'unauthorized' });
      return json(response, 200, { user: toPublicUser(user), classIds: claims.classIds });
    }

    if (method === 'POST' && path === '/v2/auth/device-approve') {
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const userCode = String(body['userCode'] ?? '').replace(/\s+/g, '');
      const entry = deviceByUserCode.get(userCode);
      if (!entry || entry.expiresAt <= Date.now()) {
        return json(response, 404, { error: 'code_expired' });
      }
      entry.approvedUserId = claims.sub;
      return json(response, 200, { ok: true });
    }

    if (method === 'GET' && path === '/v2/classes') {
      if (claims.role === 'teacher' || claims.role === 'admin') {
        const classes = await repo.listClassesForTeacher(claims.sub);
        const enriched = await Promise.all(
          classes.map(async (c) => ({
            ...c,
            memberCount: (await repo.listClassMembers(c.id)).length,
          })),
        );
        return json(response, 200, { classes: enriched });
      }
      const ids = await repo.listClassIdsForStudent(claims.sub);
      const classes = (await Promise.all(ids.map((id) => repo.getClassById(id)))).filter((c) => c !== undefined);
      return json(response, 200, { classes });
    }

    if (method === 'POST' && path === '/v2/classes') {
      if (claims.role !== 'teacher' && claims.role !== 'admin') return json(response, 403, { error: 'forbidden' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const name = String(body['name'] ?? '').trim().slice(0, 40);
      const grade = String(body['grade'] ?? 'grade8').trim().slice(0, 24);
      if (!name) return json(response, 400, { error: 'missing_name' });
      const cls = await repo.createClass({
        id: `cls_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
        schoolId: claims.schoolId,
        grade,
        name,
        teacherId: claims.sub,
        createdAt: Date.now(),
      });
      return json(response, 201, { class: cls });
    }

    const memberMatch = /^\/v2\/classes\/([^/]+)\/members(?:\/(generate|import))?$/.exec(path);
    if (memberMatch) {
      const classId = memberMatch[1]!;
      const action = memberMatch[2];
      const cls = await repo.getClassById(classId);
      if (!cls) return json(response, 404, { error: 'class_not_found' });
      if (method === 'GET' && !action) {
        const members = await repo.listClassMembers(classId);
        return json(response, 200, { class: cls, members });
      }
      if (cls.teacherId !== claims.sub) return json(response, 403, { error: 'forbidden' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      if (method === 'POST' && action === 'generate') {
        const count = Number(body['count'] ?? 40);
        if (!Number.isInteger(count) || count < 1 || count > 60) return json(response, 400, { error: 'bad_count' });
        const existing = await repo.listClassMembers(classId);
        const existingSeats = new Set(existing.map((m) => m.seat));
        for (let i = 1; i <= count; i += 1) {
          const seat = String(i);
          if (existingSeats.has(seat)) continue;
          const username = `stu_${classId.slice(-6)}_${seat}`;
          let user = await repo.findUserByUsername(username);
          if (!user) {
            user = await repo.createUser({
              id: `usr_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
              username,
              displayName: `${seat}号学生`,
              role: 'student',
              schoolId: cls.schoolId,
              passwordHash: hashPassword(generateOpaqueToken(12)),
              createdAt: Date.now(),
            });
          }
          await repo.upsertClassMember({ classId, userId: user.id, seat, displayName: user.displayName });
        }
        return json(response, 200, { members: await repo.listClassMembers(classId) });
      }
      if (method === 'POST' && action === 'import') {
        const entries = Array.isArray(body['members'])
          ? (body['members'] as { userId?: string; seat?: string; displayName?: string }[])
          : [];
        for (const item of entries) {
          const seat = String(item.seat ?? '').trim();
          const displayName = String(item.displayName ?? '').trim().slice(0, 40);
          if (!seat || !displayName) continue;
          let uid = item.userId ? (await repo.findUserById(item.userId))?.id : undefined;
          if (!uid) {
            const safeSeat = seat.toLowerCase().replace(/[^a-z0-9_.-]/g, '_') || 'x';
            const username = `stu_${classId.slice(-6)}_${safeSeat}`.slice(0, 32);
            let user = await repo.findUserByUsername(username);
            if (!user) {
              user = await repo.createUser({
                id: `usr_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
                username,
                displayName,
                role: 'student',
                schoolId: cls.schoolId,
                passwordHash: hashPassword(generateOpaqueToken(12)),
                createdAt: Date.now(),
              });
            }
            uid = user.id;
          }
          await repo.upsertClassMember({ classId, userId: uid, seat, displayName });
        }
        return json(response, 200, { members: await repo.listClassMembers(classId) });
      }
    }

    if (method === 'GET' && path === '/v2/classes/live') {
      const classIds =
        claims.role === 'student'
          ? await repo.listClassIdsForStudent(claims.sub)
          : (await repo.listClassesForTeacher(claims.sub)).map((c) => c.id);
      const rooms = await repo.listLiveRoomsForClasses(classIds);
      const enriched = await Promise.all(
        rooms.map(async (r) => ({
          roomId: r.id,
          classId: r.classId,
          className: (await repo.getClassById(r.classId))?.name ?? '课堂',
          title: r.title,
          joinCode: r.joinCode,
          autoAdmit: r.autoAdmit,
          startedAt: r.startedAt,
        })),
      );
      return json(response, 200, { rooms: enriched });
    }

    if (method === 'POST' && path === '/v2/rooms') {
      if (claims.role !== 'teacher' && claims.role !== 'admin') return json(response, 403, { error: 'forbidden' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      let classId = String(body['classId'] ?? '');
      if (!classId) {
        const existing = await repo.listClassesForTeacher(claims.sub);
        if (existing[0]) {
          classId = existing[0].id;
        } else {
          const created = await repo.createClass({
            id: `cls_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
            schoolId: claims.schoolId,
            grade: 'grade8',
            name: '默认班级',
            teacherId: claims.sub,
            createdAt: Date.now(),
          });
          classId = created.id;
        }
      }
      try {
        const room = await hub.createLiveRoom({
          classId,
          teacherId: claims.sub,
          title: String(body['title'] ?? ''),
          autoAdmit: body['autoAdmit'] !== false,
        });
        return json(response, 201, { room });
      } catch (err) {
        const msg = err instanceof Error ? err.message : 'create_failed';
        return json(response, msg === 'forbidden' ? 403 : 400, { error: msg });
      }
    }

    if (method === 'GET' && path === '/v2/rooms/live') {
      const rooms = await repo.listLiveRoomsForTeacher(claims.sub);
      return json(response, 200, { rooms });
    }

    if (method === 'POST' && path === '/v2/rooms/join-by-code') {
      if (!allowRate(`code:${clientIp(request)}`, 12, 0.2)) return json(response, 429, { error: 'rate_limited' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const code = String(body['code'] ?? '').replace(/\s+/g, '');
      if (!/^\d{6}$/.test(code)) return json(response, 400, { error: 'bad_code' });
      const room = await repo.findLiveRoomByCode(code);
      if (!room) return json(response, 404, { error: 'code_not_found' });
      const cls = await repo.getClassById(room.classId);
      return json(response, 200, {
        roomId: room.id,
        classId: room.classId,
        className: cls?.name ?? '课堂',
        title: room.title,
        autoAdmit: room.autoAdmit,
      });
    }

    const roomActionMatch = /^\/v2\/rooms\/([^/]+)\/(snapshot|end|rtc-token)$/.exec(path);
    if (roomActionMatch) {
      const roomId = roomActionMatch[1]!;
      const action = roomActionMatch[2]!;
      if (method === 'GET' && action === 'snapshot') {
        const snapshot = await hub.getSnapshot(roomId, claims);
        if (!snapshot) return json(response, 404, { error: 'room_not_found' });
        return json(response, 200, { snapshot });
      }
      if (method === 'POST' && action === 'end') {
        try {
          const room = await hub.endRoom(roomId, claims.sub);
          return json(response, 200, { room });
        } catch (err) {
          const msg = err instanceof Error ? err.message : 'end_failed';
          return json(response, msg === 'forbidden' ? 403 : 404, { error: msg });
        }
      }
      if (method === 'POST' && action === 'rtc-token') {
        const room = await repo.getRoomById(roomId);
        if (!room || room.status !== 'live') return json(response, 404, { error: 'room_not_found' });
        if (!config.trtc) {
          return json(response, 200, { enabled: false, reason: 'trtc_not_configured' });
        }
        const role = room.teacherId === claims.sub ? 'anchor' : 'audience';
        return json(response, 200, issueTrtcCredentials(config.trtc, roomId, claims.sub, role));
      }
    }

    if (path === '/v2/prepared' && method === 'GET') {
      const modParam = url.searchParams.get('module');
      const module: PracticeModule | undefined =
        modParam === 'quiz' || modParam === 'interactive' ? modParam : undefined;
      const folders = await repo.listPreparedFolders(claims.sub, module);
      return json(response, 200, { folders });
    }

    if (path === '/v2/prepared' && method === 'POST') {
      if (claims.role !== 'teacher' && claims.role !== 'admin') return json(response, 403, { error: 'forbidden' });
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const folder: PreparedFolderRecord = {
        id: `fld_${randomUUID().replace(/-/g, '').slice(0, 14)}`,
        teacherId: claims.sub,
        module: body['module'] === 'interactive' ? 'interactive' : 'quiz',
        subject: String(body['subject'] ?? '数学').slice(0, 24),
        name: String(body['name'] ?? '新建练习').trim().slice(0, 60) || '新建练习',
        drafts: Array.isArray(body['drafts']) ? (body['drafts'] as PreparedDraft[]) : [],
        allowChange: body['allowChange'] !== false,
        timerSeconds: typeof body['timerSeconds'] === 'number' ? body['timerSeconds'] : null,
        revision: 1,
        updatedAt: Date.now(),
      };
      await repo.upsertPreparedFolder(folder);
      return json(response, 201, { folder });
    }

    const prepMatch = /^\/v2\/prepared\/([^/]+)$/.exec(path);
    if (prepMatch) {
      const folderId = prepMatch[1]!;
      if (method === 'PUT') {
        const existing = await repo.getPreparedFolder(folderId);
        if (!existing || existing.teacherId !== claims.sub) return json(response, 404, { error: 'not_found' });
        const body = await parseJsonBody(request, response);
        if (!body) return;
        const updated: PreparedFolderRecord = {
          ...existing,
          name: typeof body['name'] === 'string' ? body['name'].trim().slice(0, 60) || existing.name : existing.name,
          subject: typeof body['subject'] === 'string' ? body['subject'].slice(0, 24) : existing.subject,
          drafts: Array.isArray(body['drafts']) ? (body['drafts'] as PreparedDraft[]) : existing.drafts,
          allowChange: typeof body['allowChange'] === 'boolean' ? body['allowChange'] : existing.allowChange,
          timerSeconds:
            body['timerSeconds'] === null || typeof body['timerSeconds'] === 'number'
              ? (body['timerSeconds'] as number | null)
              : existing.timerSeconds,
          revision: existing.revision + 1,
          updatedAt: Date.now(),
        };
        await repo.upsertPreparedFolder(updated);
        return json(response, 200, { folder: updated });
      }
      if (method === 'DELETE') {
        const deleted = await repo.deletePreparedFolder(folderId, claims.sub);
        return json(response, deleted ? 200 : 404, { ok: deleted });
      }
    }

    if (method === 'POST' && path === '/v2/media/presign-upload') {
      const body = await parseJsonBody(request, response);
      if (!body) return;
      const scope = body['scope'] === 'submissions' || body['scope'] === 'screen' ? body['scope'] : 'figures';
      const mime = String(body['mime'] ?? 'image/png');
      const presigned = media.presignUpload(scope, mime, claims.sub);
      if (!presigned) return json(response, 415, { error: 'unsupported_media_type' });
      return json(response, 200, presigned);
    }

    if (method === 'PUT' && path.startsWith('/v2/media/upload/')) {
      const key = decodeURIComponent(path.slice('/v2/media/upload/'.length));
      const mime = String(request.headers['content-type'] ?? 'image/png').split(';')[0]!.trim();
      const raw = await readBody(request, MAX_MEDIA_BYTES);
      if (raw === 'too_large') return json(response, 413, { error: 'body_too_large' });
      const ok = await media.putLocal(key, raw, mime);
      if (!ok) return json(response, 400, { error: 'invalid_media' });
      return json(response, 201, { key, readUrl: media.presignRead(key) });
    }

    json(response, 404, { error: 'not_found' });
  }

  await new Promise<void>((resolve, reject) => {
    server.once('error', reject);
    server.listen(config.port, config.host, () => resolve());
  });
  const port = (server.address() as AddressInfo).port;

  return {
    server,
    port,
    hub,
    repo,
    media,
    async close() {
      hub.close();
      await new Promise<void>((resolve) => wss.close(() => resolve()));
      await new Promise<void>((resolve) => {
        server.close(() => resolve());
        server.closeAllConnections();
      });
      await repo.close();
    },
  };
}
