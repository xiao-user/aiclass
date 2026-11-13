// 主进程推给界面的状态（只在本机的进程之间传，名字可以出现；网络上从不传名字）。
// 界面只读它、只发 BoardCommand，不自己维护课堂状态。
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

export interface BoardView {
  /** 题库连的哪个网关（没设过是 null）；令牌不出主进程。 */
  readonly gateway: { readonly url: string } | null;
  readonly hub: { readonly port: number; readonly addresses: readonly string[]; readonly fingerprint: string };
  readonly roster: { readonly className: string; readonly students: readonly RosterStudent[] };
  /** 磁盘上有没下课的课（大屏端崩溃或断电后可以接着上）。 */
  readonly resumable: boolean;
  readonly lesson: LessonView | null;
  /** 最近一次截屏（工具条截了屏，主窗口据此打开出题）。 */
  readonly lastCapture: { readonly url: string; readonly at: number } | null;
  /** 生成这份视图时中枢的时钟，界面据此算倒计时。 */
  readonly now: number;
}

export interface RosterStudent {
  readonly seat: string;
  readonly name: string;
  readonly bound: boolean;
}

export interface LessonView {
  readonly lessonId: string;
  readonly title: string | null;
  readonly startedAt: number;
  readonly ended: boolean;
  readonly joinLink: string | null;
  /** 二维码：每行一个字符串，'1' 是黑块。 */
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
  /** 画布正投在学生平板上（scene.changed 发的是图片）。 */
  readonly projecting: boolean;
  readonly counts: {
    readonly roster: number;
    readonly joined: number;
    readonly online: number;
    readonly hands: number;
    readonly stuck: number;
  };
  /** 本节学生平板亮屏（停在课堂页）的中位数；超过 13.5 分钟提醒老师（D 第 3 节）。 */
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
  /** 开着的题里交了几道（随堂练的进度格子）。 */
  readonly submittedOpen: number;
  readonly openCount: number;
}

export interface PendingTile {
  readonly pendingId: string;
  readonly seat: string;
  readonly name: string | null;
  /** 这个座号之前绑过别的平板。 */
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
  /** 章级知识点 ID。 */
  readonly kp: readonly string[];
  readonly status: ItemStatus;
  readonly setId: string | null;
  readonly position: number | null;
  readonly openedAt: number;
  readonly timerEndsAt: number | null;
  readonly submitted: number;
  readonly late: number;
  /** 收卷后才有：匿名分布（选项或写法 → 人数）。 */
  readonly distribution:
    readonly { readonly label: string; readonly count: number; readonly correct: boolean | null }[] | null;
  /** 揭晓后才有。 */
  readonly result: { readonly right: number; readonly wrong: number; readonly ungraded: number } | null;
  readonly evidence: EvidenceKind | null;
  /** 老师私密区才显示。 */
  readonly key: { readonly label: string; readonly status: KeyStatus };
  readonly corrections: number;
  readonly aiGenerated: boolean;
  /** 私密区：没交的、答错的、收卷后才到的（座号 + 名字）。 */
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

/** 老师在看某个学生作答时，学生端发来的作答和笔迹（不落盘）。 */
export interface StudentWorkFrame {
  readonly ref: string;
  readonly seat: string;
  readonly name: string;
  readonly itemId: string | null;
  /** 作答的文字摘要（选项、数值、式子）。 */
  readonly draft: string | null;
  /** 笔迹：每笔是 [x, y, 压力, …]，单位同学生端画布。 */
  readonly strokes: readonly {
    readonly id: string;
    readonly color: number;
    readonly width: number;
    readonly points: readonly number[];
  }[];
  readonly at: number;
}

export interface LessonReport {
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
  /** 学生 × 章级知识点：答对数 / 判了分的题数（私密区）。 */
  readonly heatmap: {
    readonly kps: readonly string[];
    readonly rows: readonly {
      readonly seat: string;
      readonly name: string;
      readonly cells: readonly (readonly [number, number] | null)[];
    }[];
  };
  /** 全班最弱的知识点（推荐课后练用）。 */
  readonly weakest: { readonly kp: string; readonly rate: number } | null;
}
