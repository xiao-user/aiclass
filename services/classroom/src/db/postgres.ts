import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Pool } from 'pg';
import type {
  AnswerKey,
  ClassMemberRecord,
  ClassRecord,
  FocusMode,
  ItemKind,
  ItemStatus,
  PracticeModule,
  PreparedDraft,
  PreparedFolderRecord,
  RoomEventRecord,
  RoomItemRecord,
  RoomRecord,
  RoomStatus,
  StudentAnswer,
  SubmissionRecord,
  UserRecord,
  UserRole,
} from '../domain/types.js';
import type { ClassroomRepository } from './repository.js';

const SCHEMA_SQL = (() => {
  try {
    return readFileSync(join(dirname(fileURLToPath(import.meta.url)), 'schema.sql'), 'utf8');
  } catch {
    return '';
  }
})();

export const EMBEDDED_SCHEMA_SQL =
  SCHEMA_SQL ||
  `
CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,
  username TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  role TEXT NOT NULL CHECK (role IN ('teacher', 'student', 'admin')),
  school_id TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  created_at BIGINT NOT NULL
);
CREATE TABLE IF NOT EXISTS refresh_tokens (
  token_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at BIGINT NOT NULL,
  revoked BOOLEAN NOT NULL DEFAULT FALSE
);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user ON refresh_tokens(user_id);
CREATE TABLE IF NOT EXISTS classes (
  id TEXT PRIMARY KEY,
  school_id TEXT NOT NULL,
  grade TEXT NOT NULL,
  name TEXT NOT NULL,
  teacher_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at BIGINT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_classes_teacher ON classes(teacher_id);
CREATE TABLE IF NOT EXISTS class_members (
  class_id TEXT NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seat TEXT NOT NULL,
  display_name TEXT NOT NULL,
  PRIMARY KEY (class_id, user_id),
  UNIQUE (class_id, seat)
);
CREATE INDEX IF NOT EXISTS idx_class_members_user ON class_members(user_id);
CREATE TABLE IF NOT EXISTS prepared_folders (
  id TEXT PRIMARY KEY,
  teacher_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  module TEXT NOT NULL CHECK (module IN ('quiz', 'interactive')),
  subject TEXT NOT NULL,
  name TEXT NOT NULL,
  drafts_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  allow_change BOOLEAN NOT NULL DEFAULT TRUE,
  timer_seconds INTEGER,
  revision INTEGER NOT NULL DEFAULT 1,
  updated_at BIGINT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_prepared_teacher_module ON prepared_folders(teacher_id, module, updated_at DESC);
CREATE TABLE IF NOT EXISTS rooms (
  id TEXT PRIMARY KEY,
  class_id TEXT NOT NULL REFERENCES classes(id) ON DELETE CASCADE,
  teacher_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  join_code TEXT NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('live', 'ended')),
  auto_admit BOOLEAN NOT NULL DEFAULT TRUE,
  focus_mode TEXT NOT NULL DEFAULT 'free',
  focus_message TEXT,
  timer_ends_at BIGINT,
  timer_label TEXT,
  screen_frame_url TEXT,
  screen_mode TEXT NOT NULL DEFAULT 'none',
  seq INTEGER NOT NULL DEFAULT 0,
  started_at BIGINT NOT NULL,
  ended_at BIGINT
);
CREATE INDEX IF NOT EXISTS idx_rooms_live_code ON rooms(join_code) WHERE status = 'live';
CREATE INDEX IF NOT EXISTS idx_rooms_class_live ON rooms(class_id) WHERE status = 'live';
CREATE TABLE IF NOT EXISTS room_items (
  id TEXT PRIMARY KEY,
  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  set_id TEXT,
  exercise_title TEXT,
  module TEXT NOT NULL CHECK (module IN ('quiz', 'interactive')),
  kind TEXT NOT NULL,
  stem TEXT NOT NULL,
  options_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  figure_urls_json JSONB NOT NULL DEFAULT '[]'::jsonb,
  status TEXT NOT NULL CHECK (status IN ('open', 'closed', 'revealed', 'voided')),
  allow_change BOOLEAN NOT NULL DEFAULT TRUE,
  key_json JSONB NOT NULL,
  opened_at BIGINT NOT NULL,
  timer_ends_at BIGINT
);
CREATE INDEX IF NOT EXISTS idx_room_items_room ON room_items(room_id, opened_at);
CREATE TABLE IF NOT EXISTS submissions (
  id TEXT PRIMARY KEY,
  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  item_id TEXT NOT NULL REFERENCES room_items(id) ON DELETE CASCADE,
  student_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  seat TEXT NOT NULL,
  client_msg_id TEXT NOT NULL,
  answer_json JSONB NOT NULL,
  is_correct BOOLEAN,
  is_late BOOLEAN NOT NULL DEFAULT FALSE,
  submitted_at BIGINT NOT NULL,
  UNIQUE (room_id, item_id, student_id),
  UNIQUE (room_id, student_id, client_msg_id)
);
CREATE INDEX IF NOT EXISTS idx_submissions_room_item ON submissions(room_id, item_id);
CREATE TABLE IF NOT EXISTS room_events (
  room_id TEXT NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  seq INTEGER NOT NULL,
  type TEXT NOT NULL,
  payload_json JSONB NOT NULL,
  created_at BIGINT NOT NULL,
  PRIMARY KEY (room_id, seq)
);
`;

function mapUser(row: Record<string, unknown>): UserRecord {
  return {
    id: String(row['id']),
    username: String(row['username']),
    displayName: String(row['display_name']),
    role: String(row['role']) as UserRole,
    schoolId: String(row['school_id']),
    passwordHash: String(row['password_hash']),
    createdAt: Number(row['created_at']),
  };
}

function mapClass(row: Record<string, unknown>): ClassRecord {
  return {
    id: String(row['id']),
    schoolId: String(row['school_id']),
    grade: String(row['grade']),
    name: String(row['name']),
    teacherId: String(row['teacher_id']),
    createdAt: Number(row['created_at']),
  };
}

function mapRoom(row: Record<string, unknown>): RoomRecord {
  return {
    id: String(row['id']),
    classId: String(row['class_id']),
    teacherId: String(row['teacher_id']),
    title: String(row['title']),
    joinCode: String(row['join_code']),
    status: String(row['status']) as RoomStatus,
    autoAdmit: Boolean(row['auto_admit']),
    focusMode: String(row['focus_mode']) as FocusMode,
    focusMessage: row['focus_message'] === null ? null : String(row['focus_message']),
    timerEndsAt: row['timer_ends_at'] === null ? null : Number(row['timer_ends_at']),
    timerLabel: row['timer_label'] === null ? null : String(row['timer_label']),
    screenFrameUrl: row['screen_frame_url'] === null ? null : String(row['screen_frame_url']),
    screenMode: String(row['screen_mode']) as 'none' | 'static' | 'trtc',
    seq: Number(row['seq']),
    startedAt: Number(row['started_at']),
    endedAt: row['ended_at'] === null ? null : Number(row['ended_at']),
  };
}

function mapPrepared(row: Record<string, unknown>): PreparedFolderRecord {
  return {
    id: String(row['id']),
    teacherId: String(row['teacher_id']),
    module: String(row['module']) as PracticeModule,
    subject: String(row['subject']),
    name: String(row['name']),
    drafts: row['drafts_json'] as PreparedDraft[],
    allowChange: Boolean(row['allow_change']),
    timerSeconds: row['timer_seconds'] === null ? null : Number(row['timer_seconds']),
    revision: Number(row['revision']),
    updatedAt: Number(row['updated_at']),
  };
}

function mapItem(row: Record<string, unknown>): RoomItemRecord {
  return {
    id: String(row['id']),
    roomId: String(row['room_id']),
    setId: row['set_id'] === null ? null : String(row['set_id']),
    exerciseTitle: row['exercise_title'] === null ? null : String(row['exercise_title']),
    module: String(row['module']) as PracticeModule,
    kind: String(row['kind']) as ItemKind,
    stem: String(row['stem']),
    options: row['options_json'] as { key: string; text: string }[],
    figureUrls: row['figure_urls_json'] as string[],
    status: String(row['status']) as ItemStatus,
    allowChange: Boolean(row['allow_change']),
    key: row['key_json'] as AnswerKey,
    openedAt: Number(row['opened_at']),
    timerEndsAt: row['timer_ends_at'] === null ? null : Number(row['timer_ends_at']),
  };
}

function mapSubmission(row: Record<string, unknown>): SubmissionRecord {
  return {
    id: String(row['id']),
    roomId: String(row['room_id']),
    itemId: String(row['item_id']),
    studentId: String(row['student_id']),
    seat: String(row['seat']),
    clientMsgId: String(row['client_msg_id']),
    answer: row['answer_json'] as StudentAnswer,
    isCorrect: row['is_correct'] === null ? null : Boolean(row['is_correct']),
    isLate: Boolean(row['is_late']),
    submittedAt: Number(row['submitted_at']),
  };
}

export class PostgresRepository implements ClassroomRepository {
  private readonly pool: Pool;

  constructor(databaseUrl: string) {
    this.pool = new Pool({
      connectionString: databaseUrl,
      max: 16,
      idleTimeoutMillis: 30_000,
      connectionTimeoutMillis: 5_000,
    });
  }

  async init(): Promise<void> {
    await this.pool.query(EMBEDDED_SCHEMA_SQL);
  }

  async close(): Promise<void> {
    await this.pool.end();
  }

  async createUser(user: UserRecord): Promise<UserRecord> {
    await this.pool.query(
      `INSERT INTO users (id, username, display_name, role, school_id, password_hash, created_at)
       VALUES ($1, $2, $3, $4, $5, $6, $7)`,
      [user.id, user.username, user.displayName, user.role, user.schoolId, user.passwordHash, user.createdAt],
    );
    return user;
  }

  async findUserById(id: string): Promise<UserRecord | undefined> {
    const res = await this.pool.query('SELECT * FROM users WHERE id = $1', [id]);
    return res.rows[0] ? mapUser(res.rows[0] as Record<string, unknown>) : undefined;
  }

  async findUserByUsername(username: string): Promise<UserRecord | undefined> {
    const res = await this.pool.query('SELECT * FROM users WHERE username = $1', [username]);
    return res.rows[0] ? mapUser(res.rows[0] as Record<string, unknown>) : undefined;
  }

  async saveRefreshToken(tokenHash: string, userId: string, expiresAt: number): Promise<void> {
    await this.pool.query(
      `INSERT INTO refresh_tokens (token_hash, user_id, expires_at, revoked)
       VALUES ($1, $2, $3, FALSE)
       ON CONFLICT (token_hash) DO UPDATE SET expires_at = EXCLUDED.expires_at, revoked = FALSE`,
      [tokenHash, userId, expiresAt],
    );
  }

  async consumeRefreshToken(tokenHash: string, nowMs: number): Promise<string | undefined> {
    const res = await this.pool.query(
      `UPDATE refresh_tokens SET revoked = TRUE
       WHERE token_hash = $1 AND revoked = FALSE AND expires_at > $2
       RETURNING user_id`,
      [tokenHash, nowMs],
    );
    return res.rows[0] ? String((res.rows[0] as Record<string, unknown>)['user_id']) : undefined;
  }

  async revokeRefreshToken(tokenHash: string): Promise<void> {
    await this.pool.query('UPDATE refresh_tokens SET revoked = TRUE WHERE token_hash = $1', [tokenHash]);
  }

  async createClass(cls: ClassRecord): Promise<ClassRecord> {
    await this.pool.query(
      `INSERT INTO classes (id, school_id, grade, name, teacher_id, created_at)
       VALUES ($1, $2, $3, $4, $5, $6)`,
      [cls.id, cls.schoolId, cls.grade, cls.name, cls.teacherId, cls.createdAt],
    );
    return cls;
  }

  async getClassById(id: string): Promise<ClassRecord | undefined> {
    const res = await this.pool.query('SELECT * FROM classes WHERE id = $1', [id]);
    return res.rows[0] ? mapClass(res.rows[0] as Record<string, unknown>) : undefined;
  }

  async listClassesForTeacher(teacherId: string): Promise<readonly ClassRecord[]> {
    const res = await this.pool.query('SELECT * FROM classes WHERE teacher_id = $1 ORDER BY created_at DESC', [
      teacherId,
    ]);
    return res.rows.map((r) => mapClass(r as Record<string, unknown>));
  }

  async listClassIdsForStudent(userId: string): Promise<readonly string[]> {
    const res = await this.pool.query('SELECT class_id FROM class_members WHERE user_id = $1', [userId]);
    return res.rows.map((r) => String((r as Record<string, unknown>)['class_id']));
  }

  async listClassMembers(classId: string): Promise<readonly ClassMemberRecord[]> {
    const res = await this.pool.query(
      `SELECT class_id, user_id, seat, display_name FROM class_members
       WHERE class_id = $1
       ORDER BY CASE WHEN seat ~ '^[0-9]+$' THEN seat::int ELSE 999999 END, seat`,
      [classId],
    );
    return res.rows.map((r) => {
      const row = r as Record<string, unknown>;
      return {
        classId: String(row['class_id']),
        userId: String(row['user_id']),
        seat: String(row['seat']),
        displayName: String(row['display_name']),
      };
    });
  }

  async upsertClassMember(member: ClassMemberRecord): Promise<void> {
    await this.pool.query('DELETE FROM class_members WHERE class_id = $1 AND seat = $2 AND user_id <> $3', [
      member.classId,
      member.seat,
      member.userId,
    ]);
    await this.pool.query(
      `INSERT INTO class_members (class_id, user_id, seat, display_name)
       VALUES ($1, $2, $3, $4)
       ON CONFLICT (class_id, user_id)
       DO UPDATE SET seat = EXCLUDED.seat, display_name = EXCLUDED.display_name`,
      [member.classId, member.userId, member.seat, member.displayName],
    );
  }

  async listPreparedFolders(teacherId: string, module?: PracticeModule): Promise<readonly PreparedFolderRecord[]> {
    const res = module
      ? await this.pool.query(
          'SELECT * FROM prepared_folders WHERE teacher_id = $1 AND module = $2 ORDER BY updated_at DESC',
          [teacherId, module],
        )
      : await this.pool.query('SELECT * FROM prepared_folders WHERE teacher_id = $1 ORDER BY updated_at DESC', [
          teacherId,
        ]);
    return res.rows.map((r) => mapPrepared(r as Record<string, unknown>));
  }

  async getPreparedFolder(id: string): Promise<PreparedFolderRecord | undefined> {
    const res = await this.pool.query('SELECT * FROM prepared_folders WHERE id = $1', [id]);
    return res.rows[0] ? mapPrepared(res.rows[0] as Record<string, unknown>) : undefined;
  }

  async upsertPreparedFolder(folder: PreparedFolderRecord): Promise<void> {
    await this.pool.query(
      `INSERT INTO prepared_folders
       (id, teacher_id, module, subject, name, drafts_json, allow_change, timer_seconds, revision, updated_at)
       VALUES ($1,$2,$3,$4,$5,$6::jsonb,$7,$8,$9,$10)
       ON CONFLICT (id) DO UPDATE SET
         module = EXCLUDED.module,
         subject = EXCLUDED.subject,
         name = EXCLUDED.name,
         drafts_json = EXCLUDED.drafts_json,
         allow_change = EXCLUDED.allow_change,
         timer_seconds = EXCLUDED.timer_seconds,
         revision = EXCLUDED.revision,
         updated_at = EXCLUDED.updated_at`,
      [
        folder.id,
        folder.teacherId,
        folder.module,
        folder.subject,
        folder.name,
        JSON.stringify(folder.drafts),
        folder.allowChange,
        folder.timerSeconds,
        folder.revision,
        folder.updatedAt,
      ],
    );
  }

  async deletePreparedFolder(id: string, teacherId: string): Promise<boolean> {
    const res = await this.pool.query('DELETE FROM prepared_folders WHERE id = $1 AND teacher_id = $2', [
      id,
      teacherId,
    ]);
    return (res.rowCount ?? 0) > 0;
  }

  async createRoom(room: RoomRecord): Promise<void> {
    await this.pool.query(
      `INSERT INTO rooms
       (id, class_id, teacher_id, title, join_code, status, auto_admit, focus_mode, focus_message,
        timer_ends_at, timer_label, screen_frame_url, screen_mode, seq, started_at, ended_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16)`,
      [
        room.id,
        room.classId,
        room.teacherId,
        room.title,
        room.joinCode,
        room.status,
        room.autoAdmit,
        room.focusMode,
        room.focusMessage,
        room.timerEndsAt,
        room.timerLabel,
        room.screenFrameUrl,
        room.screenMode,
        room.seq,
        room.startedAt,
        room.endedAt,
      ],
    );
  }

  async getRoomById(id: string): Promise<RoomRecord | undefined> {
    const res = await this.pool.query('SELECT * FROM rooms WHERE id = $1', [id]);
    return res.rows[0] ? mapRoom(res.rows[0] as Record<string, unknown>) : undefined;
  }

  async findLiveRoomByCode(joinCode: string): Promise<RoomRecord | undefined> {
    const res = await this.pool.query(`SELECT * FROM rooms WHERE status = 'live' AND join_code = $1 LIMIT 1`, [
      joinCode,
    ]);
    return res.rows[0] ? mapRoom(res.rows[0] as Record<string, unknown>) : undefined;
  }

  async listLiveRoomsForClasses(classIds: readonly string[]): Promise<readonly RoomRecord[]> {
    if (classIds.length === 0) return [];
    const res = await this.pool.query(
      `SELECT * FROM rooms WHERE status = 'live' AND class_id = ANY($1::text[]) ORDER BY started_at DESC`,
      [classIds],
    );
    return res.rows.map((r) => mapRoom(r as Record<string, unknown>));
  }

  async listLiveRoomsForTeacher(teacherId: string): Promise<readonly RoomRecord[]> {
    const res = await this.pool.query(
      `SELECT * FROM rooms WHERE status = 'live' AND teacher_id = $1 ORDER BY started_at DESC`,
      [teacherId],
    );
    return res.rows.map((r) => mapRoom(r as Record<string, unknown>));
  }

  async updateRoom(room: RoomRecord): Promise<void> {
    await this.pool.query(
      `UPDATE rooms SET
         title=$2, status=$3, auto_admit=$4, focus_mode=$5, focus_message=$6,
         timer_ends_at=$7, timer_label=$8, screen_frame_url=$9, screen_mode=$10,
         seq=$11, ended_at=$12
       WHERE id=$1`,
      [
        room.id,
        room.title,
        room.status,
        room.autoAdmit,
        room.focusMode,
        room.focusMessage,
        room.timerEndsAt,
        room.timerLabel,
        room.screenFrameUrl,
        room.screenMode,
        room.seq,
        room.endedAt,
      ],
    );
  }

  async addRoomItems(items: readonly RoomItemRecord[]): Promise<void> {
    for (const item of items) {
      await this.pool.query(
        `INSERT INTO room_items
         (id, room_id, set_id, exercise_title, module, kind, stem, options_json, figure_urls_json,
          status, allow_change, key_json, opened_at, timer_ends_at)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8::jsonb,$9::jsonb,$10,$11,$12::jsonb,$13,$14)`,
        [
          item.id,
          item.roomId,
          item.setId,
          item.exerciseTitle,
          item.module,
          item.kind,
          item.stem,
          JSON.stringify(item.options),
          JSON.stringify(item.figureUrls),
          item.status,
          item.allowChange,
          JSON.stringify(item.key),
          item.openedAt,
          item.timerEndsAt,
        ],
      );
    }
  }

  async listRoomItems(roomId: string): Promise<readonly RoomItemRecord[]> {
    const res = await this.pool.query('SELECT * FROM room_items WHERE room_id = $1 ORDER BY opened_at ASC', [roomId]);
    return res.rows.map((r) => mapItem(r as Record<string, unknown>));
  }

  async updateRoomItem(item: RoomItemRecord): Promise<void> {
    await this.pool.query('UPDATE room_items SET status=$2, key_json=$3::jsonb WHERE id=$1', [
      item.id,
      item.status,
      JSON.stringify(item.key),
    ]);
  }

  async upsertSubmission(
    sub: SubmissionRecord,
  ): Promise<{ readonly record: SubmissionRecord; readonly duplicate: boolean }> {
    const existingMsg = await this.pool.query(
      'SELECT * FROM submissions WHERE room_id=$1 AND student_id=$2 AND client_msg_id=$3',
      [sub.roomId, sub.studentId, sub.clientMsgId],
    );
    if (existingMsg.rows[0]) {
      return { record: mapSubmission(existingMsg.rows[0] as Record<string, unknown>), duplicate: true };
    }
    const res = await this.pool.query(
      `INSERT INTO submissions
       (id, room_id, item_id, student_id, seat, client_msg_id, answer_json, is_correct, is_late, submitted_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7::jsonb,$8,$9,$10)
       ON CONFLICT (room_id, item_id, student_id) DO UPDATE SET
         client_msg_id = EXCLUDED.client_msg_id,
         answer_json = EXCLUDED.answer_json,
         is_correct = EXCLUDED.is_correct,
         is_late = EXCLUDED.is_late,
         submitted_at = EXCLUDED.submitted_at
       RETURNING *`,
      [
        sub.id,
        sub.roomId,
        sub.itemId,
        sub.studentId,
        sub.seat,
        sub.clientMsgId,
        JSON.stringify(sub.answer),
        sub.isCorrect,
        sub.isLate,
        sub.submittedAt,
      ],
    );
    return { record: mapSubmission(res.rows[0] as Record<string, unknown>), duplicate: false };
  }

  async listSubmissions(roomId: string): Promise<readonly SubmissionRecord[]> {
    const res = await this.pool.query('SELECT * FROM submissions WHERE room_id = $1 ORDER BY submitted_at ASC', [
      roomId,
    ]);
    return res.rows.map((r) => mapSubmission(r as Record<string, unknown>));
  }

  async appendRoomEvent(event: RoomEventRecord): Promise<void> {
    await this.pool.query(
      `INSERT INTO room_events (room_id, seq, type, payload_json, created_at)
       VALUES ($1, $2, $3, $4::jsonb, $5)
       ON CONFLICT (room_id, seq) DO NOTHING`,
      [event.roomId, event.seq, event.type, JSON.stringify(event.payload), event.createdAt],
    );
  }

  async listRoomEventsSince(roomId: string, afterSeq: number, limit = 200): Promise<readonly RoomEventRecord[]> {
    const res = await this.pool.query(
      'SELECT room_id, seq, type, payload_json, created_at FROM room_events WHERE room_id=$1 AND seq>$2 ORDER BY seq ASC LIMIT $3',
      [roomId, afterSeq, limit],
    );
    return res.rows.map((r) => {
      const row = r as Record<string, unknown>;
      return {
        roomId: String(row['room_id']),
        seq: Number(row['seq']),
        type: String(row['type']),
        payload: row['payload_json'] as Record<string, unknown>,
        createdAt: Number(row['created_at']),
      };
    });
  }
}
