import type {
  ClassMemberRecord,
  ClassRecord,
  PreparedFolderRecord,
  RoomEventRecord,
  RoomItemRecord,
  RoomRecord,
  SubmissionRecord,
  UserRecord,
} from '../domain/types.js';

export interface ClassroomRepository {
  init(): Promise<void>;
  close(): Promise<void>;

  createUser(user: UserRecord): Promise<UserRecord>;
  findUserById(id: string): Promise<UserRecord | undefined>;
  findUserByUsername(username: string): Promise<UserRecord | undefined>;

  saveRefreshToken(tokenHash: string, userId: string, expiresAt: number): Promise<void>;
  consumeRefreshToken(tokenHash: string, nowMs: number): Promise<string | undefined>;
  revokeRefreshToken(tokenHash: string): Promise<void>;

  createClass(cls: ClassRecord): Promise<ClassRecord>;
  getClassById(id: string): Promise<ClassRecord | undefined>;
  listClassesForTeacher(teacherId: string): Promise<readonly ClassRecord[]>;
  listClassIdsForStudent(userId: string): Promise<readonly string[]>;
  listClassMembers(classId: string): Promise<readonly ClassMemberRecord[]>;
  upsertClassMember(member: ClassMemberRecord): Promise<void>;

  listPreparedFolders(teacherId: string, module?: 'quiz' | 'interactive'): Promise<readonly PreparedFolderRecord[]>;
  getPreparedFolder(id: string): Promise<PreparedFolderRecord | undefined>;
  upsertPreparedFolder(folder: PreparedFolderRecord): Promise<void>;
  deletePreparedFolder(id: string, teacherId: string): Promise<boolean>;

  createRoom(room: RoomRecord): Promise<void>;
  getRoomById(id: string): Promise<RoomRecord | undefined>;
  findLiveRoomByCode(joinCode: string): Promise<RoomRecord | undefined>;
  listLiveRoomsForClasses(classIds: readonly string[]): Promise<readonly RoomRecord[]>;
  listLiveRoomsForTeacher(teacherId: string): Promise<readonly RoomRecord[]>;
  updateRoom(room: RoomRecord): Promise<void>;

  addRoomItems(items: readonly RoomItemRecord[]): Promise<void>;
  listRoomItems(roomId: string): Promise<readonly RoomItemRecord[]>;
  updateRoomItem(item: RoomItemRecord): Promise<void>;

  upsertSubmission(sub: SubmissionRecord): Promise<{ readonly record: SubmissionRecord; readonly duplicate: boolean }>;
  listSubmissions(roomId: string): Promise<readonly SubmissionRecord[]>;

  appendRoomEvent(event: RoomEventRecord): Promise<void>;
  listRoomEventsSince(roomId: string, afterSeq: number, limit?: number): Promise<readonly RoomEventRecord[]>;
}

export class MemoryRepository implements ClassroomRepository {
  private readonly users = new Map<string, UserRecord>();
  private readonly usersByUsername = new Map<string, UserRecord>();
  private readonly refreshTokens = new Map<string, { userId: string; expiresAt: number; revoked: boolean }>();
  private readonly classes = new Map<string, ClassRecord>();
  private readonly members = new Map<string, Map<string, ClassMemberRecord>>();
  private readonly prepared = new Map<string, PreparedFolderRecord>();
  private readonly rooms = new Map<string, RoomRecord>();
  private readonly roomItems = new Map<string, Map<string, RoomItemRecord>>();
  private readonly submissions = new Map<string, SubmissionRecord[]>();
  private readonly events = new Map<string, RoomEventRecord[]>();

  async init(): Promise<void> {}
  async close(): Promise<void> {}

  async createUser(user: UserRecord): Promise<UserRecord> {
    if (this.usersByUsername.has(user.username)) {
      throw new Error('username_exists');
    }
    this.users.set(user.id, user);
    this.usersByUsername.set(user.username, user);
    return user;
  }

  async findUserById(id: string): Promise<UserRecord | undefined> {
    return this.users.get(id);
  }

  async findUserByUsername(username: string): Promise<UserRecord | undefined> {
    return this.usersByUsername.get(username);
  }

  async saveRefreshToken(tokenHash: string, userId: string, expiresAt: number): Promise<void> {
    this.refreshTokens.set(tokenHash, { userId, expiresAt, revoked: false });
  }

  async consumeRefreshToken(tokenHash: string, nowMs: number): Promise<string | undefined> {
    const entry = this.refreshTokens.get(tokenHash);
    if (!entry || entry.revoked || entry.expiresAt <= nowMs) return undefined;
    entry.revoked = true;
    return entry.userId;
  }

  async revokeRefreshToken(tokenHash: string): Promise<void> {
    const entry = this.refreshTokens.get(tokenHash);
    if (entry) entry.revoked = true;
  }

  async createClass(cls: ClassRecord): Promise<ClassRecord> {
    this.classes.set(cls.id, cls);
    return cls;
  }

  async getClassById(id: string): Promise<ClassRecord | undefined> {
    return this.classes.get(id);
  }

  async listClassesForTeacher(teacherId: string): Promise<readonly ClassRecord[]> {
    return [...this.classes.values()]
      .filter((c) => c.teacherId === teacherId)
      .sort((a, b) => b.createdAt - a.createdAt);
  }

  async listClassIdsForStudent(userId: string): Promise<readonly string[]> {
    const result: string[] = [];
    for (const [classId, map] of this.members) {
      if (map.has(userId)) result.push(classId);
    }
    return result;
  }

  async listClassMembers(classId: string): Promise<readonly ClassMemberRecord[]> {
    const map = this.members.get(classId);
    if (!map) return [];
    return [...map.values()].sort((a, b) => Number(a.seat) - Number(b.seat));
  }

  async upsertClassMember(member: ClassMemberRecord): Promise<void> {
    let map = this.members.get(member.classId);
    if (!map) {
      map = new Map();
      this.members.set(member.classId, map);
    }
    for (const [uid, existing] of map) {
      if (existing.seat === member.seat && uid !== member.userId) {
        map.delete(uid);
      }
    }
    map.set(member.userId, member);
  }

  async listPreparedFolders(teacherId: string, module?: 'quiz' | 'interactive'): Promise<readonly PreparedFolderRecord[]> {
    return [...this.prepared.values()]
      .filter((f) => f.teacherId === teacherId && (module === undefined || f.module === module))
      .sort((a, b) => b.updatedAt - a.updatedAt);
  }

  async getPreparedFolder(id: string): Promise<PreparedFolderRecord | undefined> {
    return this.prepared.get(id);
  }

  async upsertPreparedFolder(folder: PreparedFolderRecord): Promise<void> {
    this.prepared.set(folder.id, folder);
  }

  async deletePreparedFolder(id: string, teacherId: string): Promise<boolean> {
    const existing = this.prepared.get(id);
    if (!existing || existing.teacherId !== teacherId) return false;
    return this.prepared.delete(id);
  }

  async createRoom(room: RoomRecord): Promise<void> {
    this.rooms.set(room.id, room);
  }

  async getRoomById(id: string): Promise<RoomRecord | undefined> {
    return this.rooms.get(id);
  }

  async findLiveRoomByCode(joinCode: string): Promise<RoomRecord | undefined> {
    for (const room of this.rooms.values()) {
      if (room.status === 'live' && room.joinCode === joinCode) return room;
    }
    return undefined;
  }

  async listLiveRoomsForClasses(classIds: readonly string[]): Promise<readonly RoomRecord[]> {
    const allowed = new Set(classIds);
    return [...this.rooms.values()]
      .filter((r) => r.status === 'live' && allowed.has(r.classId))
      .sort((a, b) => b.startedAt - a.startedAt);
  }

  async listLiveRoomsForTeacher(teacherId: string): Promise<readonly RoomRecord[]> {
    return [...this.rooms.values()]
      .filter((r) => r.status === 'live' && r.teacherId === teacherId)
      .sort((a, b) => b.startedAt - a.startedAt);
  }

  async updateRoom(room: RoomRecord): Promise<void> {
    this.rooms.set(room.id, room);
  }

  async addRoomItems(items: readonly RoomItemRecord[]): Promise<void> {
    for (const item of items) {
      let map = this.roomItems.get(item.roomId);
      if (!map) {
        map = new Map();
        this.roomItems.set(item.roomId, map);
      }
      map.set(item.id, item);
    }
  }

  async listRoomItems(roomId: string): Promise<readonly RoomItemRecord[]> {
    const map = this.roomItems.get(roomId);
    if (!map) return [];
    return [...map.values()].sort((a, b) => a.openedAt - b.openedAt);
  }

  async updateRoomItem(item: RoomItemRecord): Promise<void> {
    let map = this.roomItems.get(item.roomId);
    if (!map) {
      map = new Map();
      this.roomItems.set(item.roomId, map);
    }
    map.set(item.id, item);
  }

  async upsertSubmission(
    sub: SubmissionRecord,
  ): Promise<{ readonly record: SubmissionRecord; readonly duplicate: boolean }> {
    let list = this.submissions.get(sub.roomId);
    if (!list) {
      list = [];
      this.submissions.set(sub.roomId, list);
    }
    const byMsg = list.find((s) => s.studentId === sub.studentId && s.clientMsgId === sub.clientMsgId);
    if (byMsg) return { record: byMsg, duplicate: true };
    const idx = list.findIndex((s) => s.itemId === sub.itemId && s.studentId === sub.studentId);
    if (idx >= 0) {
      list[idx] = sub;
    } else {
      list.push(sub);
    }
    return { record: sub, duplicate: false };
  }

  async listSubmissions(roomId: string): Promise<readonly SubmissionRecord[]> {
    return [...(this.submissions.get(roomId) ?? [])];
  }

  async appendRoomEvent(event: RoomEventRecord): Promise<void> {
    let list = this.events.get(event.roomId);
    if (!list) {
      list = [];
      this.events.set(event.roomId, list);
    }
    list.push(event);
    if (list.length > 1000) list.splice(0, list.length - 1000);
  }

  async listRoomEventsSince(roomId: string, afterSeq: number, limit = 200): Promise<readonly RoomEventRecord[]> {
    return (this.events.get(roomId) ?? []).filter((e) => e.seq > afterSeq).slice(0, limit);
  }
}
