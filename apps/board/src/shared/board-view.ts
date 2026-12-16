import type { ToolbarOrientation, ToolbarPanelKind, WindowKind, WindowRole } from './commands';
import type {
  DevicePlatform,
  EvidenceKind,
  FocusMode,
  ItemKind,
  ItemSource,
  KeyStatus,
  PresencePage,
  PresenceState,
} from '@aiclass/classroom-protocol';

export interface WindowView {
  readonly activeTool: WindowKind;
  readonly toolbar: {
    readonly orientation: ToolbarOrientation;
    readonly folded: boolean;
    readonly panelOpen: boolean;
    readonly panel: ToolbarPanelKind;
  };
  readonly kind: WindowRole;
  readonly windows: readonly {
    readonly kind: WindowKind;
    readonly open: boolean;
    readonly visible: boolean;
    readonly focused: boolean;
  }[];
  readonly mode: 'full' | 'windowed' | 'toolbar';
  readonly mm: number;
  readonly displays: readonly { readonly id: number; readonly label: string; readonly current: boolean }[];
}

export interface SystemTimerState {
  readonly endsAt: number | null;
  readonly label: string | null;
  readonly durationMs?: number;
  readonly pausedMs?: number;
}

export interface AppUpdateView {
  readonly supported: boolean;
  readonly status: 'idle' | 'checking' | 'latest' | 'downloading' | 'downloaded' | 'error';
  readonly version?: string;
  readonly progress?: number;
  readonly message?: string;
}

export interface BoardView {
  readonly appVersion?: string;
  readonly update?: AppUpdateView;
  readonly classroomConnection?: 'connecting' | 'connected' | 'offline' | 'unauthorized';
  readonly prepared?: import('./prepared').PreparedSet;
  readonly preparation?: import('./prepared').PreparedIndex;
  readonly practiceLibraryRevision?: number;
  readonly practiceReviewTarget?: import('./prepared').PracticeModule;
  readonly timer?: SystemTimerState;
  readonly projection?: { readonly displayId: number | null; readonly error: string | null };
  readonly window?: WindowView;
  readonly gateway: { readonly url: string } | null;
  readonly hub: { readonly port: number; readonly addresses: readonly string[]; readonly fingerprint: string };
  readonly roster: {
    readonly school?: string;
    readonly grade?: string;
    readonly className: string;
    readonly students: readonly RosterStudent[];
  };
  readonly resumable: boolean;
  readonly lesson: LessonView | null;
  readonly lastCapture: {
    readonly at: number;
    readonly purpose: 'quick' | 'image';
    readonly batch?: boolean;
    readonly review?: boolean;
    readonly folderId?: string;
    readonly module?: import('./prepared').PracticeModule;
    readonly subject?: string;
    readonly preferDaily?: boolean;
    readonly paused?: boolean;
    readonly frame?: { readonly url: string; readonly width: number; readonly height: number } | null;
    readonly frameError?: string | null;
    readonly defaultKind?: ItemKind;
    readonly defaultOptionCount?: number;
  } | null;
  readonly now: number;
}

export interface RosterStudent {
  readonly seat: string;
  readonly name: string;
  readonly bound: boolean;
}

export interface LessonView {
  readonly statisticsRevision: number;
  readonly lessonId: string;
  readonly title: string | null;
  readonly startedAt: number;
  readonly ended: boolean;
  readonly joinLink: string | null;
  readonly qr: readonly string[] | null;
  readonly focus: { readonly mode: FocusMode; readonly message: string | null };
  readonly timer: { readonly endsAt: number | null; readonly label: string | null } | null;
  readonly students: readonly StudentTile[];
  readonly pending: readonly PendingTile[];
  readonly items: readonly ItemView[];
  readonly buzz: BuzzView | null;
  readonly lastPick: { readonly seat: string; readonly name: string; readonly at: number } | null;
  readonly viewing: { readonly ref: string; readonly seat: string; readonly name: string } | null;
  readonly share: { readonly seats: readonly string[]; readonly anonymous: boolean } | null;
  readonly projecting: boolean;
  readonly counts: {
    readonly roster: number;
    readonly joined: number;
    readonly online: number;
    readonly hands: number;
    readonly stuck: number;
  };
  readonly screenTime: { readonly medianActiveMs: number; readonly overLimit: boolean };
}

export interface StudentTile {
  readonly seat: string;
  readonly name: string;
  readonly ref: string | null;
  readonly online: boolean;
  readonly presence: PresenceState | null;
  readonly page: PresencePage | null;
  readonly hand: boolean;
  readonly stuck: boolean;
  readonly platform: DevicePlatform | null;
  readonly submittedOpen: number;
  readonly openCount: number;
}

export interface PendingTile {
  readonly pendingId: string;
  readonly seat: string;
  readonly name: string | null;
  readonly rebind: boolean;
}

export type ItemStatus = 'open' | 'closed' | 'revealed' | 'voided';

export interface ItemView {
  readonly itemId: string;
  readonly kind: ItemKind;
  readonly source: ItemSource;
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  readonly figureUrls: readonly string[];
  readonly kp: readonly string[];
  readonly status: ItemStatus;
  readonly exerciseTitle?: string;
  readonly printedNumber?: number;
  readonly setId: string | null;
  readonly position: number | null;
  readonly openedAt: number;
  readonly timerEndsAt: number | null;
  readonly submitted: number;
  readonly late: number;
  readonly excludedLate: number;
  readonly distribution:
    readonly { readonly label: string; readonly count: number; readonly correct: boolean | null }[] | null;
  readonly result: { readonly right: number; readonly wrong: number; readonly ungraded: number } | null;
  readonly evidence: EvidenceKind | null;
  readonly key: { readonly label: string; readonly status: KeyStatus };
  readonly corrections: number;
  readonly aiGenerated: boolean;
  readonly privateLists: {
    readonly missing: readonly string[];
    readonly wrong: readonly string[];
    readonly late: readonly { readonly ref: string; readonly label: string }[];
  };
}

export interface BuzzView {
  readonly buzzId: string;
  readonly phase: 'arming' | 'open' | 'closed';
  readonly armAt: number;
  readonly closesAt: number;
  readonly outcome: 'won' | 'none' | 'cancelled' | null;
  readonly winner: { readonly seat: string; readonly name: string } | null;
  readonly eligible: number;
}

export interface StudentWorkFrame {
  readonly ref: string;
  readonly seat: string;
  readonly name: string;
  readonly itemId: string | null;
  readonly draft: string | null;
  readonly strokes: readonly {
    readonly id: string;
    readonly color: number;
    readonly width: number;
    readonly points: readonly number[];
  }[];
  readonly at: number;
}

export interface LessonReport {
  readonly exercises: readonly import('./exercise-statistics').ExerciseStatistics[];
  readonly title: string | null;
  readonly startedAt: number;
  readonly endedAt: number | null;
  readonly joined: number;
  readonly items: readonly {
    readonly itemId: string;
    readonly stem: string;
    readonly kind: ItemKind;
    readonly submitted: number;
    readonly right: number;
    readonly wrong: number;
    readonly rate: number | null;
    readonly kp: readonly string[];
  }[];
  readonly heatmap: {
    readonly kps: readonly string[];
    readonly rows: readonly {
      readonly seat: string;
      readonly name: string;
      readonly cells: readonly (readonly [number, number] | null)[];
    }[];
  };
  readonly weakest: { readonly kp: string; readonly rate: number } | null;
}
