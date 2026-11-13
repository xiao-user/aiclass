// 中枢的领域事件：一节课的全部状态都由这串事件回放出来，先写进日志再生效（F 第 4 节"先落盘再发出"）。
// 事件里记的是"决定"（比如揭晓时每个人的对错），不是"怎么算"：判分规则以后变了，回放结果也不变。
import type {
  Answer,
  AnswerKey,
  DevicePlatform,
  EvidenceKind,
  FocusCapability,
  FocusMode,
  ItemPublic,
  PresencePage,
  PresenceState,
  Scene,
  SignalKind,
  VoidReason,
} from '@aiclass/classroom-protocol';
import type { Verdict } from './judge';

export type StudentRef = string;

interface At {
  /** 中枢的时钟（毫秒）。设备时间不可信，只用中枢的。 */
  readonly at: number;
}

export type DomainEvent = At &
  (
    | { readonly t: 'lesson.started'; readonly lessonId: string; readonly title?: string; readonly joinToken: string }
    | {
        readonly t: 'student.joined';
        readonly ref: StudentRef;
        readonly seat: string;
        readonly installId: string;
        readonly platform: DevicePlatform;
        readonly appVersion: string;
        readonly focus: FocusCapability;
      }
    | {
        readonly t: 'student.presence';
        readonly ref: StudentRef;
        readonly state: PresenceState;
        readonly page: PresencePage;
      }
    | { readonly t: 'student.signal'; readonly ref: StudentRef; readonly signal: SignalKind; readonly on: boolean }
    | { readonly t: 'focus.set'; readonly mode: FocusMode; readonly message?: string }
    | { readonly t: 'timer.set'; readonly remainingMs: number | null; readonly label?: string }
    | {
        readonly t: 'item.opened';
        readonly item: ItemPublic;
        readonly key: AnswerKey;
        readonly solution?: string;
        readonly allowChange: boolean;
        readonly timerMs?: number;
        readonly setId?: string;
        readonly position?: number;
      }
    | { readonly t: 'item.shown'; readonly ref: StudentRef; readonly itemId: string }
    | {
        readonly t: 'answer.accepted';
        readonly ref: StudentRef;
        readonly itemId: string;
        readonly submissionId: string;
        readonly answer: Answer;
        readonly elapsedMs: number;
        readonly createdOffline: boolean;
        readonly lateAfterClose: boolean;
        readonly seq: number;
      }
    | { readonly t: 'item.closed'; readonly itemId: string }
    | {
        readonly t: 'item.revealed';
        readonly itemId: string;
        readonly verdicts: Readonly<Record<StudentRef, Verdict>>;
        readonly evidence: EvidenceKind;
        /** 收卷后才到的离线作答里，老师决定不算的（对错记 null）。改判时沿用。 */
        readonly excludedLate: readonly StudentRef[];
      }
    | {
        readonly t: 'item.corrected';
        readonly itemId: string;
        readonly key: AnswerKey;
        readonly solution?: string;
        readonly verdicts: Readonly<Record<StudentRef, Verdict>>;
        readonly evidence: EvidenceKind;
      }
    | { readonly t: 'item.voided'; readonly itemId: string; readonly reason: VoidReason }
    | { readonly t: 'student.picked'; readonly ref: StudentRef }
    | {
        readonly t: 'buzz.opened';
        readonly buzzId: string;
        readonly armAt: number;
        readonly closesAt: number;
        readonly eligible: readonly StudentRef[];
      }
    | {
        readonly t: 'buzz.closed';
        readonly buzzId: string;
        readonly outcome: 'won' | 'none' | 'cancelled';
        readonly winner?: StudentRef;
      }
    | { readonly t: 'view.started'; readonly viewId: string; readonly ref: StudentRef }
    | { readonly t: 'view.stopped'; readonly viewId: string; readonly ref: StudentRef }
    | {
        readonly t: 'share.started';
        readonly refs: readonly StudentRef[];
        readonly anonymous: boolean;
        readonly itemId?: string;
      }
    | { readonly t: 'share.stopped'; readonly refs: readonly StudentRef[] }
    | { readonly t: 'scene.changed'; readonly scene: Scene }
    | {
        readonly t: 'practice.suggested';
        readonly kp: string;
        readonly skill?: string;
        readonly refs: readonly StudentRef[];
      }
    | { readonly t: 'lesson.ended' }
  );

export type DomainEventType = DomainEvent['t'];
export type EventOf<T extends DomainEventType> = Extract<DomainEvent, { t: T }>;
