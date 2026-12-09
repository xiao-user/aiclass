export type UserRole = 'teacher' | 'student' | 'admin';
export type PracticeModule = 'quiz' | 'interactive';
export type FocusMode = 'free' | 'answering' | 'locked';
export type ItemKind = 'choice' | 'multi_choice' | 'true_false' | 'number' | 'expression' | 'subjective';
export type ItemStatus = 'open' | 'closed' | 'revealed' | 'voided';
export type RoomStatus = 'live' | 'ended';

export interface UserRecord {
  readonly id: string;
  readonly username: string;
  readonly displayName: string;
  readonly role: UserRole;
  readonly schoolId: string;
  readonly passwordHash: string;
  readonly createdAt: number;
}

export interface PublicUser {
  readonly id: string;
  readonly username: string;
  readonly displayName: string;
  readonly role: UserRole;
  readonly schoolId: string;
}

export interface ClassRecord {
  readonly id: string;
  readonly schoolId: string;
  readonly grade: string;
  readonly name: string;
  readonly teacherId: string;
  readonly createdAt: number;
}

export interface ClassMemberRecord {
  readonly classId: string;
  readonly userId: string;
  readonly seat: string;
  readonly displayName: string;
}

export interface AnswerKey {
  readonly kind: 'choice' | 'multi_choice' | 'true_false' | 'number' | 'expression' | 'none';
  readonly option?: string;
  readonly options?: readonly string[];
  readonly value?: boolean;
  readonly text?: string;
  readonly answerLabel?: string;
}

export interface StudentAnswer {
  readonly kind: 'choice' | 'multi_choice' | 'true_false' | 'number' | 'expression' | 'ink' | 'photo';
  readonly option?: string;
  readonly options?: readonly string[];
  readonly value?: boolean;
  readonly text?: string;
  readonly imageUrl?: string;
  readonly strokesJson?: string;
}

export interface PreparedDraft {
  readonly problemId: string;
  readonly kind: ItemKind;
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  readonly figureUrls: readonly string[];
  readonly kp: readonly string[];
  readonly key: AnswerKey;
  readonly solution?: string;
}

export interface PreparedFolderRecord {
  readonly id: string;
  readonly teacherId: string;
  readonly module: PracticeModule;
  readonly subject: string;
  readonly name: string;
  readonly drafts: readonly PreparedDraft[];
  readonly allowChange: boolean;
  readonly timerSeconds: number | null;
  readonly revision: number;
  readonly updatedAt: number;
}

export interface RoomRecord {
  readonly id: string;
  readonly classId: string;
  readonly teacherId: string;
  readonly title: string;
  readonly joinCode: string;
  readonly status: RoomStatus;
  readonly autoAdmit: boolean;
  readonly focusMode: FocusMode;
  readonly focusMessage: string | null;
  readonly timerEndsAt: number | null;
  readonly timerLabel: string | null;
  readonly screenFrameUrl: string | null;
  readonly screenMode: 'none' | 'static' | 'trtc';
  readonly seq: number;
  readonly startedAt: number;
  readonly endedAt: number | null;
}

export interface RoomItemRecord {
  readonly id: string;
  readonly roomId: string;
  readonly setId: string | null;
  readonly exerciseTitle: string | null;
  readonly module: PracticeModule;
  readonly kind: ItemKind;
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  readonly figureUrls: readonly string[];
  readonly status: ItemStatus;
  readonly allowChange: boolean;
  readonly key: AnswerKey;
  readonly openedAt: number;
  readonly timerEndsAt: number | null;
}

export interface SubmissionRecord {
  readonly id: string;
  readonly roomId: string;
  readonly itemId: string;
  readonly studentId: string;
  readonly seat: string;
  readonly clientMsgId: string;
  readonly answer: StudentAnswer;
  readonly isCorrect: boolean | null;
  readonly isLate: boolean;
  readonly submittedAt: number;
}

export interface RoomEventRecord {
  readonly roomId: string;
  readonly seq: number;
  readonly type: string;
  readonly payload: Record<string, unknown>;
  readonly createdAt: number;
}

export interface StudentLivePresence {
  readonly userId: string;
  readonly seat: string;
  readonly displayName: string;
  readonly online: boolean;
  readonly joined: boolean;
  readonly hand: boolean;
  readonly stuck: boolean;
  readonly presence: 'active' | 'background' | 'offline';
  readonly submittedOpen: number;
  readonly openCount: number;
}

export interface PendingAdmission {
  readonly userId: string;
  readonly seat: string;
  readonly displayName: string;
  readonly requestedAt: number;
}

export interface BuzzState {
  readonly buzzId: string;
  readonly openedAt: number;
  readonly closesAt: number;
  readonly winner: { readonly userId: string; readonly seat: string; readonly displayName: string } | null;
  readonly closed: boolean;
}

export interface RoomSnapshot {
  readonly room: RoomRecord;
  readonly className: string;
  readonly students: readonly StudentLivePresence[];
  readonly pending: readonly PendingAdmission[];
  readonly items: readonly RoomItemView[];
  readonly buzz: BuzzState | null;
  readonly lastPick: { readonly userId: string; readonly seat: string; readonly displayName: string; readonly at: number } | null;
  readonly viewingStudentId: string | null;
  readonly counts: {
    readonly roster: number;
    readonly joined: number;
    readonly online: number;
    readonly hands: number;
    readonly stuck: number;
    readonly pending: number;
  };
}

export interface RoomItemView {
  readonly id: string;
  readonly setId: string | null;
  readonly exerciseTitle: string | null;
  readonly module: PracticeModule;
  readonly kind: ItemKind;
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  readonly figureUrls: readonly string[];
  readonly status: ItemStatus;
  readonly allowChange: boolean;
  readonly openedAt: number;
  readonly timerEndsAt: number | null;
  readonly key?: AnswerKey;
  readonly submittedCount: number;
  readonly correctCount: number;
  readonly wrongCount: number;
  readonly distribution: readonly { readonly label: string; readonly count: number; readonly correct: boolean | null }[];
  readonly mySubmission?: SubmissionRecord;
}

export interface JwtClaims {
  readonly sub: string;
  readonly username: string;
  readonly name: string;
  readonly role: UserRole;
  readonly schoolId: string;
  readonly classIds: readonly string[];
  readonly seat?: string;
  readonly iat: number;
  readonly exp: number;
}

export interface WsClientFrame {
  readonly type: string;
  readonly reqId?: string;
  readonly [key: string]: unknown;
}

export interface WsServerFrame {
  readonly type: string;
  readonly reqId?: string;
  readonly seq?: number;
  readonly [key: string]: unknown;
}
