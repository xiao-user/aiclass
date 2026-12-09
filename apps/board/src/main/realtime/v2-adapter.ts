import type {
  BoardView,
  ItemView,
  LessonReport,
  LessonView,
  StudentTile,
  StudentWorkFrame,
} from '../../shared/board-view';
import type { BoardCommand, CommandResult } from '../../shared/commands';
import type { PreparedFolder } from '../../shared/prepared';
import type { ScreenFrame } from '../board/screen-projection';
import type { FileStore } from '../hub/store/file-store';
import { RealtimeClassroomClient, type V2AuthSession, type V2ConnectionState } from './v2-client';

const EMPTY_VIEW: BoardView = {
  gateway: null,
  hub: { port: 0, addresses: [], fingerprint: '' },
  roster: { className: '', students: [] },
  resumable: false,
  lesson: null,
  lastCapture: null,
  now: 0,
};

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
    joinLink: joinCode ? `${origin}/v2/join?code=${joinCode}` : null,
    qr: null,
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

export class V2ClassroomAdapter {
  private readonly origin: string;
  private readonly client: RealtimeClassroomClient;
  private snapshot: BoardView = EMPTY_VIEW;
  private activeClassId: string | undefined;
  private activeRoomId: string | undefined;
  private prepared: PreparedFolder | undefined;
  private workListener: ((frame: StudentWorkFrame | null) => void) | undefined;
  private readonly updateListeners = new Set<() => void>();

  constructor(origin: string, session: V2AuthSession) {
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
      ...(this.prepared ? { prepared: this.prepared } : {}),
      classroomConnection: mapConnection(this.client.connectionState),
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

  async execute(command: BoardCommand, files: FileStore): Promise<CommandResult> {
    try {
      switch (command.c) {
        case 'lesson.start': {
          let classId = this.activeClassId;
          if (!classId) {
            const existing = await this.client.listClasses();
            classId = existing[0]?.id ?? (await this.client.createClass('默认班级')).id;
            this.activeClassId = classId;
          }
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
        default:
          return { ok: false, error: 'unsupported_v2_command' };
      }
    } catch (error) {
      return { ok: false, error: error instanceof Error ? error.message : 'v2_command_failed' };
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

  report(): Promise<LessonReport | undefined> {
    return Promise.resolve(undefined);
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
