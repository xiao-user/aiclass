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
        readonly exerciseTitle?: string;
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
