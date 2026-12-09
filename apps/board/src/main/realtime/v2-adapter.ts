import QRCode from 'qrcode';
import type {
  BoardView,
  ItemView,
  LessonReport,
  LessonView,
  StudentTile,
  StudentWorkFrame,
} from '../../shared/board-view';
import type { BoardCommand, CommandResult } from '../../shared/commands';
import { planRosterAddition } from '../../shared/roster-input';
import type { ScreenFrame } from '../board/screen-projection';
import type { FileStore } from '../hub/store/file-store';
import { RealtimeClassroomClient, type V2AuthSession, type V2ConnectionState } from './v2-client';

export interface ClassroomBackend {
  readonly streaming: boolean;
  view(): BoardView;
  subscribe(onUpdate: () => void): () => void;
  refresh(): Promise<void>;
  execute(command: BoardCommand, files: FileStore): Promise<CommandResult>;
  startWork(ref: string, onFrame: (frame: StudentWorkFrame | null) => void): Promise<CommandResult>;
  stopWork(): Promise<CommandResult>;
  publishScreen(frame: ScreenFrame): Promise<CommandResult>;
  stopScreen(): void;
  report(): Promise<LessonReport | null>;
  close(): void;
}

const EMPTY_VIEW: BoardView = {
  gateway: null,
  hub: { port: 0, addresses: [], fingerprint: '' },
  roster: { className: '', students: [] },
  resumable: false,
  lesson: null,
  lastCapture: null,
  now: 0,
};

let qrCache: { text: string; rows: readonly string[] } | undefined;

function buildQrRows(text: string): readonly string[] {
  if (qrCache?.text === text) return qrCache.rows;
  const { modules } = QRCode.create(text, { errorCorrectionLevel: 'M' });
  const rows: string[] = [];
  for (let y = 0; y < modules.size; y += 1) {
    let row = '';
    for (let x = 0; x < modules.size; x += 1) row += modules.get(x, y) ? '1' : '0';
    rows.push(row);
  }
  qrCache = { text, rows };
  return rows;
}

function mapConnection(state: V2ConnectionState): NonNullable<BoardView['classroomConnection']> {
  if (state === 'connected') return 'connected';
  if (state === 'connecting' || state === 'reconnecting') return 'connecting';
  return 'offline';
}

export function projectV2SnapshotToLesson(raw: Record<string, unknown>, origin: string): LessonView {
  const room = (raw['room'] as Record<string, unknown> | undefined) ?? {};
  const counts = (raw['counts'] as Record<string, unknown> | undefined) ?? {};
  const rawStudents = (raw['students'] as Record<string, unknown>[] | undefined) ?? [];
  const rawPending = (raw['pending'] as Record<string, unknown>[] | undefined) ?? [];
  const rawItems = (raw['items'] as Record<string, unknown>[] | undefined) ?? [];
  const joinCode = typeof room['joinCode'] === 'string' ? room['joinCode'] : '';
  const roomId = typeof room['id'] === 'string' ? room['id'] : 'rm_live';
  const joinLink = joinCode ? `${origin}/v2/join?code=${joinCode}` : null;

  const students: StudentTile[] = rawStudents.map((s) => ({
    seat: typeof s['seat'] === 'string' ? s['seat'] : '',
    name: typeof s['displayName'] === 'string' ? s['displayName'] : '',
    ref: s['joined'] === true && typeof s['userId'] === 'string' ? s['userId'] : null,
    online: s['online'] === true,
    presence: s['presence'] === 'background' ? 'background' : s['online'] === true ? 'active' : null,
    page: null,
    hand: s['hand'] === true,
    stuck: s['stuck'] === true,
    platform: null,
    submittedOpen: typeof s['submittedOpen'] === 'number' ? s['submittedOpen'] : 0,
    openCount: typeof s['openCount'] === 'number' ? s['openCount'] : 0,
  }));

  const items: ItemView[] = rawItems.map((i) => ({
    itemId: typeof i['id'] === 'string' ? i['id'] : '',
    kind: (typeof i['kind'] === 'string' ? i['kind'] : 'choice') as ItemView['kind'],
    source: 'teacher',
    stem: typeof i['stem'] === 'string' ? i['stem'] : '',
    options: Array.isArray(i['options']) ? (i['options'] as ItemView['options']) : [],
    figureUrls: Array.isArray(i['figureUrls']) ? (i['figureUrls'] as string[]) : [],
    kp: [],
    status: (typeof i['status'] === 'string' ? i['status'] : 'open') as ItemView['status'],
    ...(typeof i['exerciseTitle'] === 'string' ? { exerciseTitle: i['exerciseTitle'] } : {}),
    setId: typeof i['setId'] === 'string' ? i['setId'] : null,
    position: null,
    openedAt: typeof i['openedAt'] === 'number' ? i['openedAt'] : Date.now(),
    timerEndsAt: typeof i['timerEndsAt'] === 'number' ? i['timerEndsAt'] : null,
    submitted: typeof i['submittedCount'] === 'number' ? i['submittedCount'] : 0,
    late: 0,
    excludedLate: 0,
    distribution: Array.isArray(i['distribution']) ? (i['distribution'] as ItemView['distribution']) : null,
    result:
      i['status'] === 'revealed'
        ? {
            right: typeof i['correctCount'] === 'number' ? i['correctCount'] : 0,
            wrong: typeof i['wrongCount'] === 'number' ? i['wrongCount'] : 0,
            ungraded: 0,
          }
        : null,
    evidence: i['status'] === 'revealed' ? 'objective' : null,
    key: { label: '', status: 'teacher_confirmed' },
    corrections: 0,
    aiGenerated: false,
    privateLists: { missing: [], late: [], wrong: [] },
  }));

  const focusMode = room['focusMode'];
  const mode: LessonView['focus']['mode'] =
    focusMode === 'locked' || focusMode === 'answering' || focusMode === 'free' ? focusMode : 'free';

  return {
    statisticsRevision: typeof room['seq'] === 'number' ? room['seq'] : 0,
    lessonId: roomId,
    title: typeof room['title'] === 'string' ? room['title'] : null,
    startedAt: typeof room['startedAt'] === 'number' ? room['startedAt'] : Date.now(),
    ended: room['status'] === 'ended',
    joinLink,
    qr: joinLink ? buildQrRows(joinLink) : null,
    focus: {
      mode,
      message: typeof room['focusMessage'] === 'string' ? room['focusMessage'] : null,
    },
    timer:
      typeof room['timerEndsAt'] === 'number'
        ? {
            endsAt: room['timerEndsAt'],
            label: typeof room['timerLabel'] === 'string' ? room['timerLabel'] : null,
          }
        : null,
    students,
    pending: rawPending.map((p) => ({
      pendingId: typeof p['userId'] === 'string' ? p['userId'] : '',
      seat: typeof p['seat'] === 'string' ? p['seat'] : '',
      name: typeof p['displayName'] === 'string' ? p['displayName'] : null,
      rebind: false,
    })),
    items,
    buzz: null,
    lastPick: null,
    viewing: null,
    share: null,
    projecting: room['screenMode'] === 'static' || room['screenMode'] === 'trtc',
    counts: {
      roster: typeof counts['roster'] === 'number' ? counts['roster'] : students.length,
      joined: typeof counts['joined'] === 'number' ? counts['joined'] : 0,
      online: typeof counts['online'] === 'number' ? counts['online'] : 0,
      hands: typeof counts['hands'] === 'number' ? counts['hands'] : 0,
      stuck: typeof counts['stuck'] === 'number' ? counts['stuck'] : 0,
    },
    screenTime: { medianActiveMs: 0, overLimit: false },
  };
}

export class V2ClassroomAdapter implements ClassroomBackend {
  private readonly origin: string;
  private readonly client: RealtimeClassroomClient;
  private snapshot: BoardView = EMPTY_VIEW;
  private activeClassId: string | undefined;
  private activeRoomId: string | undefined;
  private workListener: ((frame: StudentWorkFrame | null) => void) | undefined;
  private readonly updateListeners = new Set<() => void>();

  constructor(origin: string, session: V2AuthSession, onSessionUpdated?: (session: V2AuthSession) => void) {
    this.origin = origin.replace(/\/+$/, '');
    this.client = new RealtimeClassroomClient(
      this.origin,
      {
        onSnapshot: (raw) => {
          const lesson = projectV2SnapshotToLesson(raw, this.origin);
          const className = typeof raw['className'] === 'string' ? raw['className'] : this.snapshot.roster.className;
          this.snapshot = {
            ...this.snapshot,
            roster: {
              className,
              students: lesson.students.map((s) => ({ seat: s.seat, name: s.name, bound: s.ref !== null })),
            },
            lesson,
            now: Date.now(),
          };
          this.emit();
        },
        onWorkFrame: (frame) => {
          if (!this.workListener) return;
          const studentId = typeof frame['studentId'] === 'string' ? frame['studentId'] : '';
          const seat = typeof frame['seat'] === 'string' ? frame['seat'] : '';
          const name = typeof frame['displayName'] === 'string' ? frame['displayName'] : '';
          const itemId = typeof frame['itemId'] === 'string' ? frame['itemId'] : '';
          this.workListener({
            ref: studentId,
            seat,
            name,
            itemId: itemId || null,
            draft: typeof frame['draft'] === 'string' ? frame['draft'] : null,
            strokes: [],
            at: typeof frame['ts'] === 'number' ? frame['ts'] : Date.now(),
          });
        },
        onState: () => this.emit(),
        ...(onSessionUpdated ? { onSessionUpdated } : {}),
      },
      session,
    );
  }

  get streaming(): boolean {
    return this.client.connectionState === 'connected';
  }

  view(): BoardView {
    return {
      ...this.snapshot,
      classroomConnection: this.activeRoomId === undefined ? 'connected' : mapConnection(this.client.connectionState),
    };
  }

  subscribe(onUpdate: () => void): () => void {
    this.updateListeners.add(onUpdate);
    return () => {
      this.updateListeners.delete(onUpdate);
    };
  }

  async refresh(): Promise<void> {
    const classes = await this.client.listClasses();
    if (!this.activeClassId && classes[0]) {
      this.activeClassId = classes[0].id;
      this.snapshot = {
        ...this.snapshot,
        roster: { ...this.snapshot.roster, className: classes[0].name },
        now: Date.now(),
      };
      this.emit();
    }
  }

  private async ensureClassId(preferredName?: string): Promise<string> {
    if (this.activeClassId) return this.activeClassId;
    const existing = await this.client.listClasses();
    if (existing[0]) {
      this.activeClassId = existing[0].id;
      return existing[0].id;
    }
    const created = await this.client.createClass(preferredName?.trim() || '默认班级');
    this.activeClassId = created.id;
    return created.id;
  }

  async execute(command: BoardCommand, files: FileStore): Promise<CommandResult> {
    try {
      switch (command.c) {
        case 'roster.set': {
          const addition = planRosterAddition(command.text, this.snapshot.roster.students);
          if ('error' in addition) return { ok: false, error: addition.error };
          const classId = await this.ensureClassId(command.className);
          await this.client.importRosterMembers(
            classId,
            addition.students.map((s) => ({ seat: s.seat, displayName: s.name })),
          );
          const merged = [...this.snapshot.roster.students, ...addition.students]
            .map((s) => ({ seat: s.seat, name: s.name, bound: true }))
            .sort((a, b) => Number(a.seat) - Number(b.seat));
          this.snapshot = {
            ...this.snapshot,
            roster: {
              className: command.className?.trim() || this.snapshot.roster.className || '默认班级',
              students: merged,
            },
            now: Date.now(),
          };
          this.emit();
          return { ok: true };
        }
        case 'lesson.start': {
          const classId = await this.ensureClassId();
          const room = await this.client.startRoom(classId, command.title, true);
          this.activeRoomId = room.id;
          await this.client.connectRoom(room.id);
          return { ok: true };
        }
        case 'lesson.end': {
          if (!this.activeRoomId) return { ok: false, error: 'no_lesson' };
          await this.client.endRoom(this.activeRoomId);
          this.client.disconnect();
          this.activeRoomId = undefined;
          if (this.snapshot.lesson) {
            this.snapshot = {
              ...this.snapshot,
              lesson: { ...this.snapshot.lesson, ended: true },
              now: Date.now(),
            };
          }
          this.emit();
          return { ok: true };
        }
        case 'focus.set':
          await this.client.sendCommand('focus.set', { mode: command.mode, message: command.message });
          return { ok: true };
        case 'timer.set':
          await this.client.sendCommand('timer.set', { seconds: command.seconds, label: command.label });
          return { ok: true };
        case 'pick':
          await this.client.sendCommand('pick', { fromHands: command.fromHands });
          return { ok: true };
        case 'buzz.open':
          await this.client.sendCommand('buzz.open', {});
          return { ok: true };
        case 'buzz.cancel':
          await this.client.sendCommand('buzz.cancel', {});
          return { ok: true };
        case 'join.confirm':
          await this.client.sendCommand('admission.approve', {
            userId: command.pendingId,
            accept: command.accept,
          });
          return { ok: true };
        case 'items.open': {
          const uploadedItems = await Promise.all(
            command.drafts.map(async (draft) => {
              const figureUrls = await Promise.all(
                draft.figureUrls.map(async (url) => {
                  if (url.startsWith('http://') || url.startsWith('https://')) return url;
                  const file = await files.getAsync(url);
                  if (!file) return url;
                  return this.client.uploadMedia(
                    'figures',
                    file.bytes,
                    file.mime as 'image/png' | 'image/jpeg' | 'image/webp',
                  );
                }),
              );
              return {
                kind: draft.kind,
                stem: draft.stem,
                options: draft.options,
                figureUrls,
                key: draft.key,
              };
            }),
          );
          await this.client.sendCommand('items.open', {
            exerciseTitle: command.exerciseTitle,
            allowChange: command.allowChange,
            timerSeconds: command.timerSeconds,
            items: uploadedItems,
          });
          return { ok: true };
        }
        case 'items.close':
          await this.client.sendCommand('items.close', {});
          return { ok: true };
        case 'item.reveal':
          await this.client.sendCommand('item.reveal', { itemId: command.itemId });
          return { ok: true };
        case 'item.correct':
          await this.client.sendCommand('item.correct', { itemId: command.itemId, key: command.key });
          return { ok: true };
        case 'item.void':
          await this.client.sendCommand('item.void', { itemId: command.itemId, reason: command.reason });
          return { ok: true };
        default:
          return { ok: false, error: '课堂暂不支持此操作' };
      }
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : '云课堂操作失败' };
    }
  }

  async startWork(ref: string, onFrame: (frame: StudentWorkFrame | null) => void): Promise<CommandResult> {
    this.workListener = onFrame;
    try {
      await this.client.sendCommand('view.start', { studentId: ref });
      return { ok: true };
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : 'view_start_failed' };
    }
  }

  async stopWork(): Promise<CommandResult> {
    this.workListener = undefined;
    try {
      await this.client.sendCommand('view.stop', {});
      return { ok: true };
    } catch {
      return { ok: true };
    }
  }

  async publishScreen(frame: ScreenFrame): Promise<CommandResult> {
    try {
      const readUrl = await this.client.uploadMedia('screen', frame.bytes, 'image/jpeg');
      await this.client.sendCommand('screen.set', { mode: 'static', frameUrl: readUrl });
      return { ok: true };
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : 'screen_upload_failed' };
    }
  }

  stopScreen(): void {
    void this.client.sendCommand('screen.set', { mode: 'none', frameUrl: null }).catch(() => undefined);
  }

  report(): Promise<LessonReport | null> {
    return Promise.resolve(null);
  }

  close(): void {
    this.updateListeners.clear();
    this.workListener = undefined;
    this.client.disconnect();
  }

  private emit(): void {
    for (const listener of this.updateListeners) listener();
  }
}

export class LocalPreviewBackend implements ClassroomBackend {
  private snapshot: BoardView = EMPTY_VIEW;
  private readonly listeners = new Set<() => void>();
  private seq = 1;

  get streaming(): boolean {
    return true;
  }

  view(): BoardView {
    return { ...this.snapshot, now: Date.now() };
  }

  subscribe(onUpdate: () => void): () => void {
    this.listeners.add(onUpdate);
    return () => {
      this.listeners.delete(onUpdate);
    };
  }

  refresh(): Promise<void> {
    return Promise.resolve();
  }

  execute(command: BoardCommand): Promise<CommandResult> {
    const now = Date.now();
    switch (command.c) {
      case 'roster.set': {
        const addition = planRosterAddition(command.text, this.snapshot.roster.students);
        if ('error' in addition) return Promise.resolve({ ok: false, error: addition.error });
        const students = [...this.snapshot.roster.students, ...addition.students]
          .map((s) => ({ seat: s.seat, name: s.name, bound: false }))
          .sort((a, b) => Number(a.seat) - Number(b.seat));
        this.snapshot = {
          ...this.snapshot,
          roster: { className: command.className?.trim() || this.snapshot.roster.className, students },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      }
      case 'lesson.start': {
        const lessonId = `les_preview_${now}`;
        const joinLink = `https://classroom.aiclass.local/v2/join?code=482916`;
        this.snapshot = {
          ...this.snapshot,
          lesson: {
            statisticsRevision: this.seq++,
            lessonId,
            title: command.title || '课堂预览',
            startedAt: now,
            ended: false,
            joinLink,
            qr: buildQrRows(joinLink),
            focus: { mode: 'free', message: null },
            timer: null,
            students: this.snapshot.roster.students.map((s) => ({
              seat: s.seat,
              name: s.name,
              ref: null,
              online: false,
              presence: null,
              page: null,
              hand: false,
              stuck: false,
              platform: null,
              submittedOpen: 0,
              openCount: 0,
            })),
            pending: [],
            items: [],
            buzz: null,
            lastPick: null,
            viewing: null,
            share: null,
            projecting: false,
            counts: {
              roster: this.snapshot.roster.students.length,
              joined: 0,
              online: 0,
              hands: 0,
              stuck: 0,
            },
            screenTime: { medianActiveMs: 0, overLimit: false },
          },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      }
      case 'lesson.end':
        if (!this.snapshot.lesson) return Promise.resolve({ ok: false, error: 'no_lesson' });
        this.snapshot = {
          ...this.snapshot,
          lesson: { ...this.snapshot.lesson, ended: true },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      case 'focus.set':
        if (!this.snapshot.lesson) return Promise.resolve({ ok: false, error: 'no_lesson' });
        this.snapshot = {
          ...this.snapshot,
          lesson: { ...this.snapshot.lesson, focus: { mode: command.mode, message: command.message } },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      case 'timer.set':
        if (!this.snapshot.lesson) return Promise.resolve({ ok: true });
        this.snapshot = {
          ...this.snapshot,
          lesson: {
            ...this.snapshot.lesson,
            timer: command.seconds === null ? null : { endsAt: now + command.seconds * 1000, label: command.label },
          },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      case 'items.open': {
        if (!this.snapshot.lesson) return Promise.resolve({ ok: false, error: 'no_lesson' });
        const newItems: ItemView[] = command.drafts.map((d, idx) => ({
          itemId: `itm_${now}_${idx}`,
          kind: d.kind,
          source: d.source,
          stem: d.stem,
          options: d.options,
          figureUrls: d.figureUrls,
          kp: d.kp,
          status: 'open',
          ...(command.exerciseTitle ? { exerciseTitle: command.exerciseTitle } : {}),
          setId: command.drafts.length > 1 ? `set_${now}` : null,
          position: idx + 1,
          openedAt: now,
          timerEndsAt: command.timerSeconds ? now + command.timerSeconds * 1000 : null,
          submitted: 0,
          late: 0,
          excludedLate: 0,
          distribution: null,
          result: null,
          evidence: null,
          key: { label: '', status: 'teacher_confirmed' },
          corrections: 0,
          aiGenerated: d.aiGenerated,
          privateLists: { missing: [], late: [], wrong: [] },
        }));
        this.snapshot = {
          ...this.snapshot,
          lesson: {
            ...this.snapshot.lesson,
            statisticsRevision: this.seq++,
            focus: { mode: 'answering', message: null },
            items: [...this.snapshot.lesson.items, ...newItems],
          },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      }
      case 'items.close':
        if (!this.snapshot.lesson) return Promise.resolve({ ok: false, error: 'no_lesson' });
        this.snapshot = {
          ...this.snapshot,
          lesson: {
            ...this.snapshot.lesson,
            statisticsRevision: this.seq++,
            items: this.snapshot.lesson.items.map((i) => (i.status === 'open' ? { ...i, status: 'closed' } : i)),
          },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      case 'item.reveal':
        if (!this.snapshot.lesson) return Promise.resolve({ ok: false, error: 'no_lesson' });
        this.snapshot = {
          ...this.snapshot,
          lesson: {
            ...this.snapshot.lesson,
            statisticsRevision: this.seq++,
            items: this.snapshot.lesson.items.map((i) =>
              i.itemId === command.itemId
                ? { ...i, status: 'revealed', result: { right: 0, wrong: 0, ungraded: 0 } }
                : i,
            ),
          },
        };
        this.emit();
        return Promise.resolve({ ok: true });
      default:
        return Promise.resolve({ ok: true });
    }
  }

  startWork(): Promise<CommandResult> {
    return Promise.resolve({ ok: true });
  }

  stopWork(): Promise<CommandResult> {
    return Promise.resolve({ ok: true });
  }

  publishScreen(): Promise<CommandResult> {
    return Promise.resolve({ ok: true });
  }

  stopScreen(): void {}

  report(): Promise<LessonReport | null> {
    return Promise.resolve(null);
  }

  close(): void {
    this.listeners.clear();
  }

  private emit(): void {
    for (const fn of this.listeners) fn();
  }
}
