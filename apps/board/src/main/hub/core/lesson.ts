// 一节课的状态机（纯逻辑，不碰网络和文件）。
// 用法：指令方法（openItems、submit……）只做判断、返回事件，不改状态；调用方把事件写进日志后再 apply。
// 回放：Lesson.replay(事件) 得到完全相同的状态（决定都记在事件里）。
import type {
  Answer,
  AnswerAckBody,
  AnswerAckStatus,
  AnswerKey,
  AnswerSubmitBody,
  DevicePlatform,
  EvidenceKind,
  FocusCapability,
  FocusMode,
  FocusSetting,
  ItemPublic,
  PresencePage,
  PresenceState,
  Scene,
  SignalKind,
  VoidReason,
} from '@aiclass/classroom-protocol';
import type { DomainEvent, EventOf, StudentRef } from './events';
import { answerText, judgeAnswer, type Verdict } from './judge';

export type LessonError =
  | 'lesson_ended'
  | 'item_exists'
  | 'item_not_found'
  | 'item_not_open'
  | 'item_not_closed'
  | 'item_not_revealed'
  | 'item_open'
  | 'bad_key'
  | 'bad_item_count'
  | 'buzz_active'
  | 'no_buzz'
  | 'nobody_eligible'
  | 'student_not_joined'
  | 'seat_taken'
  | 'bad_share';

export type Decision =
  { readonly ok: true; readonly events: readonly DomainEvent[] } | { readonly ok: false; readonly error: LessonError };

const ok = (...events: DomainEvent[]): Decision => ({ ok: true, events });
const fail = (error: LessonError): Decision => ({ ok: false, error });

export interface StudentState {
  readonly ref: StudentRef;
  readonly seat: string;
  readonly installId: string;
  readonly platform: DevicePlatform;
  readonly appVersion: string;
  readonly focusCapability: FocusCapability;
  readonly joinedAt: number;
  presence: PresenceState;
  page: PresencePage;
  presenceSince: number;
  /** 本节里平板亮着、停在课堂页的累计毫秒（D：亮屏计时）。 */
  activeMs: number;
  hand: boolean;
  stuck: boolean;
  /** 已处理过的学生端数据帧的最大 seq（重连后去重）。 */
  lastSeq: number;
}

export interface Submission {
  readonly submissionId: string;
  readonly answer: Answer;
  readonly at: number;
  readonly elapsedMs: number;
  readonly createdOffline: boolean;
  readonly lateAfterClose: boolean;
}

export type ItemStatus = 'open' | 'closed' | 'revealed' | 'voided';

export interface ItemState {
  readonly itemId: string;
  readonly item: ItemPublic;
  key: AnswerKey;
  solution: string | undefined;
  readonly allowChange: boolean;
  readonly setId: string | undefined;
  readonly position: number | undefined;
  readonly openedAt: number;
  readonly timerEndsAt: number | undefined;
  status: ItemStatus;
  closedAt: number | undefined;
  revealedAt: number | undefined;
  /** 每个学生的有效作答（allowChange 时以最后一份为准，否则第一份）。 */
  readonly submissions: Map<StudentRef, Submission>;
  /** 收过的每个 submissionId 是谁的，重发时回 duplicate。 */
  readonly submissionIds: Map<string, StudentRef>;
  readonly shownAt: Map<StudentRef, number>;
  verdicts: Map<StudentRef, Verdict> | undefined;
  evidence: EvidenceKind | undefined;
  excludedLate: ReadonlySet<StudentRef>;
  corrections: number;
  voidReason: VoidReason | undefined;
}

export interface BuzzState {
  readonly buzzId: string;
  readonly openedAt: number;
  readonly armAt: number;
  readonly closesAt: number;
  readonly eligible: ReadonlySet<StudentRef>;
  outcome: 'won' | 'none' | 'cancelled' | undefined;
  winner: StudentRef | undefined;
  closedAt: number | undefined;
}

export interface ItemSpec {
  readonly item: ItemPublic;
  readonly key: AnswerKey;
  readonly solution?: string;
}

export interface JoinInput {
  readonly ref: StudentRef;
  readonly seat: string;
  readonly installId: string;
  readonly platform: DevicePlatform;
  readonly appVersion: string;
  readonly focus: FocusCapability;
}

/** 答案键可信才按客观作答记学情（D 第 6 节）。 */
const TRUSTED_KEYS = new Set(['corroborated', 'verified', 'teacher_confirmed']);

/** 这种答案键能不能配这道题。 */
export function keyFits(item: ItemPublic, key: AnswerKey): boolean {
  if (key.kind === 'none') return true;
  if (key.kind !== item.kind) return false;
  const optionKeys = new Set(item.problem.options.map((option) => option.key));
  if (key.kind === 'choice') return optionKeys.has(key.option);
  if (key.kind === 'multi_choice')
    return key.options.length > 0 && key.options.every((option) => optionKeys.has(option));
  return true;
}

/** 这份作答的形状和题对不对得上（选项要在题目的选项里）。 */
export function answerFits(item: ItemPublic, answer: Answer): boolean {
  const optionKeys = new Set(item.problem.options.map((option) => option.key));
  switch (item.kind) {
    case 'choice':
      return answer.kind === 'choice' && optionKeys.has(answer.option);
    case 'multi_choice':
      return answer.kind === 'multi_choice' && answer.options.every((option) => optionKeys.has(option));
    case 'true_false':
      return answer.kind === 'true_false';
    case 'number':
      return answer.kind === 'number';
    case 'expression':
      return answer.kind === 'expression' || answer.kind === 'number';
    case 'subjective':
      return answer.kind === 'ink' || answer.kind === 'photo';
  }
}

export interface RevealOptions {
  /** 联网判出来的结果：键是作答的文字（answerText），给式子题用。 */
  readonly online?: ReadonlyMap<string, boolean>;
  /** 收卷后才到的离线作答里，老师决定算的学生。 */
  readonly countLate?: ReadonlySet<StudentRef>;
}

export class Lesson {
  readonly lessonId: string;
  readonly title: string | undefined;
  readonly startedAt: number;
  readonly joinToken: string;
  endedAt: number | undefined;
  focus: FocusSetting = { mode: 'locked' };
  timer: { readonly endsAt: number | null; readonly label: string | undefined; readonly setAt: number } | undefined;
  readonly students = new Map<StudentRef, StudentState>();
  readonly items = new Map<string, ItemState>();
  buzz: BuzzState | undefined;
  readonly buzzHistory: BuzzState[] = [];
  readonly picks: { readonly ref: StudentRef; readonly at: number }[] = [];
  /** 正在看的作答：viewId → 学生。 */
  readonly views = new Map<string, StudentRef>();
  share:
    | { readonly refs: readonly StudentRef[]; readonly anonymous: boolean; readonly itemId: string | undefined }
    | undefined;
  scene: Scene | undefined;

  private constructor(started: EventOf<'lesson.started'>) {
    this.lessonId = started.lessonId;
    this.title = started.title;
    this.startedAt = started.at;
    this.joinToken = started.joinToken;
  }

  static start(
    input: { lessonId: string; title?: string; joinToken: string },
    now: number,
  ): { lesson: Lesson; event: DomainEvent } {
    const event: EventOf<'lesson.started'> = { t: 'lesson.started', at: now, ...input };
    return { lesson: new Lesson(event), event };
  }

  static replay(events: readonly DomainEvent[]): Lesson {
    const [first, ...rest] = events;
    if (first?.t !== 'lesson.started') throw new Error('日志的第一条必须是 lesson.started');
    const lesson = new Lesson(first);
    for (const event of rest) lesson.apply(event);
    return lesson;
  }

  get ended(): boolean {
    return this.endedAt !== undefined;
  }

  openItemList(): ItemState[] {
    return [...this.items.values()].filter((item) => item.status === 'open');
  }

  activeBuzz(): BuzzState | undefined {
    return this.buzz !== undefined && this.buzz.outcome === undefined ? this.buzz : undefined;
  }

  // ---------------------------------------------------------------------------
  // 学生端的帧
  // ---------------------------------------------------------------------------

  join(input: JoinInput, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    if (this.students.has(input.ref)) return ok();
    for (const student of this.students.values()) {
      if (student.seat === input.seat && student.installId !== input.installId) return fail('seat_taken');
    }
    return ok({ t: 'student.joined', at: now, ...input });
  }

  submit(
    ref: StudentRef,
    body: AnswerSubmitBody,
    seq: number,
    now: number,
  ): { events: DomainEvent[]; ack: AnswerAckBody } {
    const reply = (status: AnswerAckStatus, lateAfterClose = false) => ({
      events: [],
      ack: { itemId: body.itemId, submissionId: body.submissionId, status, lateAfterClose },
    });
    if (!this.students.has(ref)) return reply('rejected_invalid');
    const item = this.items.get(body.itemId);
    if (item === undefined) return reply('rejected_unknown_item');
    const owner = item.submissionIds.get(body.submissionId);
    if (owner !== undefined) {
      if (owner !== ref) return reply('rejected_invalid');
      const current = item.submissions.get(ref);
      return reply('duplicate', current?.submissionId === body.submissionId && current.lateAfterClose);
    }
    if (this.ended || item.status === 'revealed' || item.status === 'voided') return reply('rejected_closed');
    let lateAfterClose = false;
    if (item.status === 'closed') {
      // 收卷后才到：只有断网时就生成好的作答才收，标出来由老师决定算不算（F 第 4 节）
      if (!body.createdOffline) return reply('rejected_closed');
      lateAfterClose = true;
    }
    if (!answerFits(item.item, body.answer)) return reply('rejected_invalid');
    if (item.submissions.has(ref) && !item.allowChange) return reply('rejected_locked');
    const event: DomainEvent = {
      t: 'answer.accepted',
      at: now,
      ref,
      itemId: body.itemId,
      submissionId: body.submissionId,
      answer: body.answer,
      elapsedMs: body.elapsedMs,
      createdOffline: body.createdOffline,
      lateAfterClose,
      seq,
    };
    return {
      events: [event],
      ack: { itemId: body.itemId, submissionId: body.submissionId, status: 'accepted', lateAfterClose },
    };
  }

  shown(ref: StudentRef, itemId: string, now: number): DomainEvent[] {
    const item = this.items.get(itemId);
    if (this.ended || item === undefined || !this.students.has(ref) || item.shownAt.has(ref)) return [];
    return [{ t: 'item.shown', at: now, ref, itemId }];
  }

  presence(ref: StudentRef, state: PresenceState, page: PresencePage, now: number): DomainEvent[] {
    const student = this.students.get(ref);
    if (this.ended || student === undefined || (student.presence === state && student.page === page)) return [];
    return [{ t: 'student.presence', at: now, ref, state, page }];
  }

  signal(ref: StudentRef, signal: SignalKind, on: boolean, now: number): DomainEvent[] {
    const student = this.students.get(ref);
    if (this.ended || student === undefined) return [];
    const current = signal === 'hand' ? student.hand : student.stuck;
    return current === on ? [] : [{ t: 'student.signal', at: now, ref, signal, on }];
  }

  /** 抢答：亮起之前到的、不在名单里的、已经结束的都不算（F 的 I8）。 */
  buzzPress(
    ref: StudentRef,
    buzzId: string,
    now: number,
  ): { events: DomainEvent[]; outcome: 'won' | 'early' | 'ignored' } {
    const buzz = this.activeBuzz();
    if (this.ended || buzz === undefined || buzz.buzzId !== buzzId || !buzz.eligible.has(ref) || now > buzz.closesAt) {
      return { events: [], outcome: 'ignored' };
    }
    if (now < buzz.armAt) return { events: [], outcome: 'early' };
    return { events: [{ t: 'buzz.closed', at: now, buzzId, outcome: 'won', winner: ref }], outcome: 'won' };
  }

  // ---------------------------------------------------------------------------
  // 老师的操作
  // ---------------------------------------------------------------------------

  openItems(
    specs: readonly ItemSpec[],
    options: { readonly allowChange: boolean; readonly timerMs?: number; readonly setId?: string },
    now: number,
  ): Decision {
    if (this.ended) return fail('lesson_ended');
    if (this.activeBuzz() !== undefined) return fail('buzz_active');
    if (this.openItemList().length > 0) return fail('item_open');
    if (specs.length === 0 || specs.length > 8 || (specs.length > 1 && options.setId === undefined)) {
      return fail('bad_item_count');
    }
    const ids = new Set<string>();
    for (const spec of specs) {
      if (this.items.has(spec.item.itemId) || ids.has(spec.item.itemId)) return fail('item_exists');
      ids.add(spec.item.itemId);
      if (!keyFits(spec.item, spec.key)) return fail('bad_key');
    }
    return ok(
      ...specs.map((spec, index): DomainEvent => ({
        t: 'item.opened',
        at: now,
        item: spec.item,
        key: spec.key,
        ...(spec.solution === undefined ? {} : { solution: spec.solution }),
        allowChange: options.allowChange,
        ...(options.timerMs === undefined ? {} : { timerMs: options.timerMs }),
        ...(options.setId === undefined ? {} : { setId: options.setId, position: index + 1 }),
      })),
    );
  }

  /** 收卷：不给 itemIds 就收所有开着的题。 */
  closeItems(itemIds: readonly string[] | undefined, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    const targets = itemIds === undefined ? this.openItemList() : itemIds.map((id) => this.items.get(id));
    if (targets.length === 0) return fail('item_not_open');
    for (const item of targets) {
      if (item === undefined) return fail('item_not_found');
      if (item.status !== 'open') return fail('item_not_open');
    }
    return ok(...targets.map((item): DomainEvent => ({ t: 'item.closed', at: now, itemId: item!.itemId })));
  }

  /** 每个已加入的学生这道题的对错：本地能判的本地判，式子题用联网结果，判不了的记 null。 */
  verdictsFor(
    item: ItemState,
    key: AnswerKey,
    online: ReadonlyMap<string, boolean>,
    excludedLate: ReadonlySet<StudentRef>,
  ) {
    const verdicts: Record<StudentRef, Verdict> = {};
    for (const ref of this.students.keys()) {
      const submission = item.submissions.get(ref);
      if (submission === undefined || (submission.lateAfterClose && excludedLate.has(ref))) {
        verdicts[ref] = null;
        continue;
      }
      const local = judgeAnswer(key, submission.answer);
      if (local === 'online') {
        const text = answerText(submission.answer);
        verdicts[ref] = text === undefined ? null : (online.get(text) ?? null);
      } else {
        verdicts[ref] = local;
      }
    }
    return verdicts;
  }

  static evidenceFor(item: ItemPublic, key: AnswerKey): EvidenceKind {
    return key.kind !== 'none' && item.kind !== 'subjective' && TRUSTED_KEYS.has(key.keyStatus)
      ? 'objective'
      : 'activity_only';
  }

  /** 揭晓只能在收卷之后（F 的 I1）。 */
  reveal(itemId: string, options: RevealOptions, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    const item = this.items.get(itemId);
    if (item === undefined) return fail('item_not_found');
    if (item.status !== 'closed') return fail('item_not_closed');
    const excludedLate = [...item.submissions.entries()]
      .filter(([ref, submission]) => submission.lateAfterClose && !(options.countLate?.has(ref) ?? false))
      .map(([ref]) => ref);
    return ok({
      t: 'item.revealed',
      at: now,
      itemId,
      verdicts: this.verdictsFor(item, item.key, options.online ?? new Map(), new Set(excludedLate)),
      evidence: Lesson.evidenceFor(item.item, item.key),
      excludedLate,
    });
  }

  /** 揭晓后发现答案键错了：改判。已经计入的掌握度不回滚（D 第 6 节）。 */
  correct(
    itemId: string,
    key: AnswerKey,
    solution: string | undefined,
    online: ReadonlyMap<string, boolean>,
    now: number,
  ): Decision {
    if (this.ended) return fail('lesson_ended');
    const item = this.items.get(itemId);
    if (item === undefined) return fail('item_not_found');
    if (item.status !== 'revealed') return fail('item_not_revealed');
    if (!keyFits(item.item, key)) return fail('bad_key');
    return ok({
      t: 'item.corrected',
      at: now,
      itemId,
      key,
      ...(solution === undefined ? {} : { solution }),
      verdicts: this.verdictsFor(item, key, online, item.excludedLate),
      evidence: Lesson.evidenceFor(item.item, key),
    });
  }

  voidItem(itemId: string, reason: VoidReason, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    const item = this.items.get(itemId);
    if (item === undefined) return fail('item_not_found');
    if (item.status === 'voided') return ok();
    return ok({ t: 'item.voided', at: now, itemId, reason });
  }

  setFocus(mode: FocusMode, message: string | undefined, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    if (this.focus.mode === mode && this.focus.message === message) return ok();
    return ok({ t: 'focus.set', at: now, mode, ...(message === undefined ? {} : { message }) });
  }

  setTimer(remainingMs: number | null, label: string | undefined, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    return ok({ t: 'timer.set', at: now, remainingMs, ...(label === undefined ? {} : { label }) });
  }

  pick(ref: StudentRef, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    if (!this.students.has(ref)) return fail('student_not_joined');
    return ok({ t: 'student.picked', at: now, ref });
  }

  /** 开抢答：有题开着时不行（F 的 I9）。excludeWinners = 本节抢到过的这次不参加。 */
  openBuzz(
    input: {
      readonly buzzId: string;
      readonly armDelayMs: number;
      readonly windowMs: number;
      readonly excludeWinners: boolean;
    },
    now: number,
  ): Decision {
    if (this.ended) return fail('lesson_ended');
    if (this.activeBuzz() !== undefined) return fail('buzz_active');
    if (this.openItemList().length > 0) return fail('item_open');
    const winners = new Set(this.buzzHistory.map((buzz) => buzz.winner).filter((ref) => ref !== undefined));
    const eligible = [...this.students.keys()].filter((ref) => !(input.excludeWinners && winners.has(ref)));
    if (eligible.length === 0) return fail('nobody_eligible');
    const armAt = now + input.armDelayMs;
    return ok({ t: 'buzz.opened', at: now, buzzId: input.buzzId, armAt, closesAt: armAt + input.windowMs, eligible });
  }

  /** 没人抢（到点）或老师取消。 */
  closeBuzz(outcome: 'none' | 'cancelled', now: number): Decision {
    const buzz = this.activeBuzz();
    if (buzz === undefined) return fail('no_buzz');
    return ok({ t: 'buzz.closed', at: now, buzzId: buzz.buzzId, outcome });
  }

  startView(ref: StudentRef, viewId: string, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    if (!this.students.has(ref)) return fail('student_not_joined');
    const stops = [...this.views.entries()].map(([id, who]): DomainEvent => ({
      t: 'view.stopped',
      at: now,
      viewId: id,
      ref: who,
    }));
    return ok(...stops, { t: 'view.started', at: now, viewId, ref });
  }

  stopView(now: number): Decision {
    return ok(
      ...[...this.views.entries()].map(([viewId, ref]): DomainEvent => ({ t: 'view.stopped', at: now, viewId, ref })),
    );
  }

  startShare(refs: readonly StudentRef[], anonymous: boolean, itemId: string | undefined, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    if (refs.length === 0 || refs.length > 4 || new Set(refs).size !== refs.length) return fail('bad_share');
    if (refs.some((ref) => !this.students.has(ref))) return fail('student_not_joined');
    if (itemId !== undefined && !this.items.has(itemId)) return fail('item_not_found');
    // 改投别人之前先让原来的人收到"停止展示"，不然他们的平板会一直显示在大屏上（性质测试 I4 抓到的）
    const stop: DomainEvent[] =
      this.share === undefined ? [] : [{ t: 'share.stopped', at: now, refs: this.share.refs }];
    return ok(...stop, { t: 'share.started', at: now, refs, anonymous, ...(itemId === undefined ? {} : { itemId }) });
  }

  stopShare(now: number): Decision {
    return this.share === undefined ? ok() : ok({ t: 'share.stopped', at: now, refs: this.share.refs });
  }

  setScene(scene: Scene, now: number): Decision {
    if (this.ended) return fail('lesson_ended');
    // 本来就没在投：再清一次不发事件
    if (scene.kind === 'blank' && (this.scene === undefined || this.scene.kind === 'blank')) return ok();
    return ok({ t: 'scene.changed', at: now, scene });
  }

  suggestPractice(
    kp: string,
    skill: string | undefined,
    refs: readonly StudentRef[] | undefined,
    now: number,
  ): Decision {
    const targets = refs ?? [...this.students.keys()];
    if (targets.some((ref) => !this.students.has(ref))) return fail('student_not_joined');
    if (targets.length === 0) return ok();
    return ok({ t: 'practice.suggested', at: now, kp, ...(skill === undefined ? {} : { skill }), refs: targets });
  }

  end(now: number): Decision {
    if (this.ended) return ok();
    return ok({ t: 'lesson.ended', at: now });
  }

  // ---------------------------------------------------------------------------
  // 事件生效
  // ---------------------------------------------------------------------------

  apply(event: DomainEvent): void {
    switch (event.t) {
      case 'lesson.started':
        throw new Error('lesson.started 只能是第一条');
      case 'student.joined':
        this.students.set(event.ref, {
          ref: event.ref,
          seat: event.seat,
          installId: event.installId,
          platform: event.platform,
          appVersion: event.appVersion,
          focusCapability: event.focus,
          joinedAt: event.at,
          presence: 'active',
          page: 'waiting',
          presenceSince: event.at,
          activeMs: 0,
          hand: false,
          stuck: false,
          lastSeq: 0,
        });
        return;
      case 'student.presence': {
        const student = this.requireStudent(event.ref);
        if (student.presence === 'active') student.activeMs += event.at - student.presenceSince;
        student.presence = event.state;
        student.page = event.page;
        student.presenceSince = event.at;
        return;
      }
      case 'student.signal': {
        const student = this.requireStudent(event.ref);
        if (event.signal === 'hand') student.hand = event.on;
        else student.stuck = event.on;
        return;
      }
      case 'focus.set':
        this.focus = { mode: event.mode, ...(event.message === undefined ? {} : { message: event.message }) };
        return;
      case 'timer.set':
        this.timer = {
          endsAt: event.remainingMs === null ? null : event.at + event.remainingMs,
          label: event.label,
          setAt: event.at,
        };
        return;
      case 'item.opened':
        this.items.set(event.item.itemId, {
          itemId: event.item.itemId,
          item: event.item,
          key: event.key,
          solution: event.solution,
          allowChange: event.allowChange,
          setId: event.setId,
          position: event.position,
          openedAt: event.at,
          timerEndsAt: event.timerMs === undefined ? undefined : event.at + event.timerMs,
          status: 'open',
          closedAt: undefined,
          revealedAt: undefined,
          submissions: new Map(),
          submissionIds: new Map(),
          shownAt: new Map(),
          verdicts: undefined,
          evidence: undefined,
          excludedLate: new Set(),
          corrections: 0,
          voidReason: undefined,
        });
        return;
      case 'item.shown':
        this.requireItem(event.itemId).shownAt.set(event.ref, event.at);
        return;
      case 'answer.accepted': {
        const item = this.requireItem(event.itemId);
        item.submissions.set(event.ref, {
          submissionId: event.submissionId,
          answer: event.answer,
          at: event.at,
          elapsedMs: event.elapsedMs,
          createdOffline: event.createdOffline,
          lateAfterClose: event.lateAfterClose,
        });
        item.submissionIds.set(event.submissionId, event.ref);
        const student = this.requireStudent(event.ref);
        student.lastSeq = Math.max(student.lastSeq, event.seq);
        return;
      }
      case 'item.closed': {
        const item = this.requireItem(event.itemId);
        item.status = 'closed';
        item.closedAt = event.at;
        return;
      }
      case 'item.revealed': {
        const item = this.requireItem(event.itemId);
        item.status = 'revealed';
        item.revealedAt = event.at;
        item.verdicts = new Map(Object.entries(event.verdicts));
        item.evidence = event.evidence;
        item.excludedLate = new Set(event.excludedLate);
        return;
      }
      case 'item.corrected': {
        const item = this.requireItem(event.itemId);
        item.key = event.key;
        item.solution = event.solution ?? item.solution;
        item.verdicts = new Map(Object.entries(event.verdicts));
        item.evidence = event.evidence;
        item.corrections += 1;
        return;
      }
      case 'item.voided': {
        const item = this.requireItem(event.itemId);
        item.status = 'voided';
        item.voidReason = event.reason;
        return;
      }
      case 'student.picked':
        this.picks.push({ ref: event.ref, at: event.at });
        return;
      case 'buzz.opened':
        this.buzz = {
          buzzId: event.buzzId,
          openedAt: event.at,
          armAt: event.armAt,
          closesAt: event.closesAt,
          eligible: new Set(event.eligible),
          outcome: undefined,
          winner: undefined,
          closedAt: undefined,
        };
        this.buzzHistory.push(this.buzz);
        return;
      case 'buzz.closed': {
        const buzz = this.buzzHistory.find((candidate) => candidate.buzzId === event.buzzId);
        if (buzz === undefined) throw new Error(`没有这次抢答：${event.buzzId}`);
        buzz.outcome = event.outcome;
        buzz.winner = event.winner;
        buzz.closedAt = event.at;
        return;
      }
      case 'view.started':
        this.views.set(event.viewId, event.ref);
        return;
      case 'view.stopped':
        this.views.delete(event.viewId);
        return;
      case 'share.started':
        this.share = { refs: event.refs, anonymous: event.anonymous, itemId: event.itemId };
        return;
      case 'share.stopped':
        this.share = undefined;
        return;
      case 'scene.changed':
        this.scene = event.scene;
        return;
      case 'practice.suggested':
        return;
      case 'lesson.ended':
        this.endedAt = event.at;
        for (const item of this.items.values()) {
          if (item.status === 'open') {
            item.status = 'closed';
            item.closedAt = event.at;
          }
        }
        if (this.buzz !== undefined && this.buzz.outcome === undefined) {
          this.buzz.outcome = 'cancelled';
          this.buzz.closedAt = event.at;
        }
        this.views.clear();
        this.share = undefined;
        return;
    }
  }

  private requireStudent(ref: StudentRef): StudentState {
    const student = this.students.get(ref);
    if (student === undefined) throw new Error(`没有这个学生：${ref}`);
    return student;
  }

  private requireItem(itemId: string): ItemState {
    const item = this.items.get(itemId);
    if (item === undefined) throw new Error(`没有这道题：${itemId}`);
    return item;
  }
}
