// 中枢服务：把状态机、日志、名册、网络串起来。这里是唯一会同时碰业务和 IO 的地方。
// 不引入 electron：加密（SecretBox）、时钟、随机数都从外面传进来，所以在普通 Node 里也能跑（测试、命令行模拟）。
import { createHmac, timingSafeEqual } from 'node:crypto';
import type {
  Answer,
  AnswerKey,
  ClientFrame,
  FocusMode,
  HubFrame,
  HubReplyFrame,
  ItemPublic,
  JoinRequestFrame,
  ViewFrameBody,
  VoidReason,
} from '@aiclass/classroom-protocol';
import type { DomainEvent, StudentRef } from './core/events';
import { cryptoRandom, newId, token, ulid, type Random } from './core/ids';
import { answerText, judgeAnswer } from './core/judge';
import { Lesson, type Decision, type ItemSpec, type LessonError } from './core/lesson';
import { Streams, iso, project, snapshotFor, type Outbound } from './core/projection';
import { identityFile, type HubPaths } from './paths';
import type { ProtocolValidator } from './protocol-validator';
import { EventLog } from './store/event-log';
import { FileStore, sniffImage } from './store/file-store';
import { ClassStore, normalizeSeat, type Roster } from './store/roster';
import type { SecretBox } from './store/secure-file';
import { loadOrCreateIdentity, type TlsIdentity } from './net/identity';
import { DEFAULT_PORT, buildJoinLink, lanAddresses } from './net/join-link';
import { HubServer, type Connection, type FileResult, type UploadResult } from './net/server';

export type HubResult = { readonly ok: true } | { readonly ok: false; readonly error: LessonError | HubError };
export type HubError =
  'no_lesson' | 'lesson_running' | 'bad_item' | 'no_candidates' | 'pending_not_found' | 'bad_image' | 'roster_empty';

/** 一道待发的题：itemId 由中枢分配。 */
export interface ItemDraft {
  readonly item: Omit<ItemPublic, 'itemId'>;
  readonly key: AnswerKey;
  readonly solution?: string;
}

/** 联网判式子：拿答案键和一批作答文字，回每种写法对不对（判不了的不放进结果）。 */
export type OnlineJudge = (key: AnswerKey, answers: readonly string[]) => Promise<ReadonlyMap<string, boolean>>;

export interface PendingJoin {
  readonly pendingId: string;
  readonly seat: string;
  /** 这个座号之前绑过别的设备：老师确认就换绑。 */
  readonly rebind: boolean;
  readonly at: number;
}

export interface HubOptions {
  readonly paths: HubPaths;
  readonly box: SecretBox;
  readonly validator: ProtocolValidator;
  readonly clock?: () => number;
  readonly random?: Random;
  readonly port?: number;
  readonly host?: string;
  /** 二维码里写哪些地址（默认取本机的局域网地址）。 */
  readonly addresses?: () => string[];
  readonly onlineJudge?: OnlineJudge;
  /** 状态变了（界面据此刷新，调用方自己节流）。 */
  readonly onChange?: () => void;
  /** 老师在看的那个学生发来的作答和笔迹（只在内存里转给界面，不落盘，ADR-3）。 */
  readonly onViewFrame?: (ref: StudentRef, body: ViewFrameBody) => void;
  /** 发出前严格校验每一帧（开发和测试打开）。 */
  readonly selfCheck?: boolean;
  /** 抢答：等多久亮起（随机，毫秒）、亮起后多久没人抢就结束。 */
  readonly buzz?: { readonly armMinMs: number; readonly armMaxMs: number; readonly windowMs: number };
}

const MAX_STUDENTS = 60;
const DEFAULT_BUZZ = { armMinMs: 1000, armMaxMs: 3000, windowMs: 10_000 };

interface PendingEntry extends PendingJoin {
  readonly connection: Connection;
  readonly request: JoinRequestFrame;
}

export function bindingProof(bindingKey: string, lessonId: string): string {
  return createHmac('sha256', Buffer.from(bindingKey, 'base64url')).update(lessonId).digest('base64url');
}

function sameText(a: string, b: string): boolean {
  const left = Buffer.from(a);
  const right = Buffer.from(b);
  return left.length === right.length && timingSafeEqual(left, right);
}

export class HubService {
  readonly classStore: ClassStore;
  readonly files: FileStore;
  private readonly options: HubOptions;
  private readonly clock: () => number;
  private readonly random: Random;
  private server: HubServer | undefined;
  private identity: TlsIdentity | undefined;
  private lessonValue: Lesson | undefined;
  private log: EventLog | undefined;
  private streams = new Streams();
  private readonly connections = new Map<StudentRef, Connection>();
  private readonly processedSeq = new Map<StudentRef, number>();
  private readonly httpTokens = new Map<string, StudentRef>();
  private readonly pending = new Map<string, PendingEntry>();
  private readonly itemTimers = new Map<string, NodeJS.Timeout>();
  private buzzTimer: NodeJS.Timeout | undefined;
  /** 组提交：已经生效、还没 fsync 的事件，和要等落盘后才发的帧。 */
  private unflushed: DomainEvent[] = [];
  private outgoing: { readonly connection: Connection; readonly frame: HubFrame }[] = [];
  private flushScheduled = false;

  private constructor(options: HubOptions) {
    this.options = options;
    this.clock = options.clock ?? Date.now;
    this.random = options.random ?? cryptoRandom;
    this.classStore = new ClassStore(options.paths.root, options.box);
    this.files = new FileStore(options.paths.root);
  }

  /** 准备好证书并开始监听（没上课时有人连上来会被拒）。 */
  static async start(options: HubOptions): Promise<HubService> {
    const service = new HubService(options);
    service.identity = await loadOrCreateIdentity(identityFile(options.paths, options.box));
    service.server = await HubServer.listen({
      identity: service.identity,
      port: options.port ?? DEFAULT_PORT,
      ...(options.host === undefined ? {} : { host: options.host }),
      validator: options.validator,
      clock: service.clock,
      handlers: {
        connected: () => undefined,
        frame: (connection, frame) => service.onFrame(connection, frame),
        rejected: (connection, code, detail) => service.replyError(connection, code, detail),
        closed: (connection) => service.onClosed(connection),
        file: (url, httpToken) => service.serveFile(url, httpToken),
        upload: (bytes, httpToken) => service.acceptUpload(bytes, httpToken),
      },
    });
    return service;
  }

  get lesson(): Lesson | undefined {
    return this.lessonValue;
  }

  get port(): number {
    return this.server?.port ?? 0;
  }

  get fingerprint(): string {
    return this.identity?.fingerprint ?? '';
  }

  addresses(): string[] {
    return (this.options.addresses ?? lanAddresses)();
  }

  joinLink(): string | undefined {
    const lesson = this.lessonValue;
    if (lesson === undefined || lesson.ended) return undefined;
    return buildJoinLink({
      hosts: this.addresses(),
      port: this.port,
      lessonId: lesson.lessonId,
      joinToken: lesson.joinToken,
      fingerprint: this.fingerprint,
    });
  }

  isConnected(ref: StudentRef): boolean {
    return this.connections.get(ref)?.open ?? false;
  }

  pendingJoins(): PendingJoin[] {
    return [...this.pending.values()].map(({ pendingId, seat, rebind, at }) => ({ pendingId, seat, rebind, at }));
  }

  revOf(ref: StudentRef): number {
    return this.streams.current(ref);
  }

  async close(): Promise<void> {
    this.flush();
    for (const timer of this.itemTimers.values()) clearTimeout(timer);
    if (this.buzzTimer !== undefined) clearTimeout(this.buzzTimer);
    this.log?.close();
    await this.server?.close();
  }

  // ---------------------------------------------------------------------------
  // 上课、下课、崩溃后接着上
  // ---------------------------------------------------------------------------

  setRoster(roster: Roster): void {
    this.classStore.setRoster(roster);
    this.changed();
  }

  startLesson(title?: string): HubResult {
    if (this.lessonValue !== undefined && !this.lessonValue.ended) return { ok: false, error: 'lesson_running' };
    if (this.classStore.roster.students.length === 0) return { ok: false, error: 'roster_empty' };
    const lessonId = newId('les', this.random);
    const { lesson, event } = Lesson.start(
      { lessonId, joinToken: token(this.random), ...(title === undefined || title === '' ? {} : { title }) },
      this.clock(),
    );
    this.resetLessonState();
    this.log = EventLog.create(this.options.paths.root, lessonId);
    this.log.append([event]);
    this.lessonValue = lesson;
    this.changed();
    return { ok: true };
  }

  /** 大屏端重启后接着上没下课的那节（D：重启 ≤ 20 秒回到本节课，已收作答不丢）。 */
  resumeUnfinished(): boolean {
    const [path] = EventLog.unfinished(this.options.paths.root);
    if (path === undefined) return false;
    const { log, events } = EventLog.open(path);
    const lesson = Lesson.replay(events);
    this.resetLessonState();
    for (const event of events.slice(1)) for (const out of project(lesson, event)) this.streams.next(out.to);
    for (const student of lesson.students.values()) this.processedSeq.set(student.ref, student.lastSeq);
    this.log = log;
    this.lessonValue = lesson;
    for (const item of lesson.openItemList()) this.scheduleItemTimer(item.itemId, item.timerEndsAt);
    const buzz = lesson.activeBuzz();
    if (buzz !== undefined) this.scheduleBuzzTimer(buzz.closesAt);
    this.changed();
    return true;
  }

  endLesson(): HubResult {
    const result = this.decide((lesson, now) => lesson.end(now));
    if (result.ok) {
      this.flush();
      this.log?.close();
      this.log = undefined;
      for (const connection of this.connections.values()) connection.close(1000, 'lesson ended');
    }
    return result;
  }

  private resetLessonState(): void {
    this.flush();
    this.log?.close();
    this.log = undefined;
    this.streams = new Streams();
    this.processedSeq.clear();
    this.httpTokens.clear();
    this.pending.clear();
    for (const connection of this.connections.values()) connection.close(1000, 'new lesson');
    this.connections.clear();
    for (const timer of this.itemTimers.values()) clearTimeout(timer);
    this.itemTimers.clear();
    if (this.buzzTimer !== undefined) clearTimeout(this.buzzTimer);
    this.buzzTimer = undefined;
  }

  // ---------------------------------------------------------------------------
  // 老师的操作
  // ---------------------------------------------------------------------------

  /** 检查全班 / 随堂练：发一道或一组题（学生端切到作答）。 */
  openItems(drafts: readonly ItemDraft[], options: { allowChange: boolean; timerMs?: number }): HubResult {
    const specs: ItemSpec[] = [];
    for (const draft of drafts) {
      const item = { ...draft.item, itemId: newId('itm', this.random) } as ItemPublic;
      if (this.options.validator.checkDefinition('ItemPublic', item) !== undefined)
        return { ok: false, error: 'bad_item' };
      if (this.options.validator.checkDefinition('AnswerKey', draft.key) !== undefined)
        return { ok: false, error: 'bad_item' };
      specs.push({ item, key: draft.key, ...(draft.solution === undefined ? {} : { solution: draft.solution }) });
    }
    const setId = specs.length > 1 ? newId('set', this.random) : undefined;
    return this.decide(
      (lesson, now) =>
        lesson.focus.mode === 'answering'
          ? lesson.setFocus('answering', lesson.focus.message, now)
          : lesson.setFocus('answering', undefined, now),
      (lesson, now) =>
        lesson.openItems(
          specs,
          {
            allowChange: options.allowChange,
            ...(options.timerMs === undefined ? {} : { timerMs: options.timerMs }),
            ...(setId === undefined ? {} : { setId }),
          },
          now,
        ),
    );
  }

  closeItems(itemIds?: readonly string[]): HubResult {
    return this.decide((lesson, now) => lesson.closeItems(itemIds, now));
  }

  /** 揭晓：式子题先联网判（判不了的记 null，老师可以之后改判）。 */
  async reveal(itemId: string, countLate: readonly StudentRef[] = []): Promise<HubResult> {
    const lesson = this.lessonValue;
    const item = lesson?.items.get(itemId);
    const online =
      item === undefined
        ? new Map<string, boolean>()
        : await this.judgeOnline(
            item.key,
            [...item.submissions.values()].map((s) => s.answer),
          );
    return this.decide((current, now) => current.reveal(itemId, { online, countLate: new Set(countLate) }, now));
  }

  async correct(itemId: string, key: AnswerKey, solution?: string): Promise<HubResult> {
    if (this.options.validator.checkDefinition('AnswerKey', key) !== undefined) return { ok: false, error: 'bad_item' };
    const item = this.lessonValue?.items.get(itemId);
    const online =
      item === undefined
        ? new Map<string, boolean>()
        : await this.judgeOnline(
            key,
            [...item.submissions.values()].map((s) => s.answer),
          );
    return this.decide((lesson, now) => lesson.correct(itemId, key, solution, online, now));
  }

  voidItem(itemId: string, reason: VoidReason): HubResult {
    return this.decide((lesson, now) => lesson.voidItem(itemId, reason, now));
  }

  setFocus(mode: FocusMode, message?: string): HubResult {
    return this.decide((lesson, now) => lesson.setFocus(mode, message, now));
  }

  setTimer(remainingMs: number | null, label?: string): HubResult {
    return this.decide((lesson, now) => lesson.setTimer(remainingMs, label, now));
  }

  /** 随机点名：只从在线的学生里抽；fromHands = 只从举手的人里抽。 */
  pickRandom(fromHands: boolean): HubResult {
    const lesson = this.lessonValue;
    if (lesson === undefined) return { ok: false, error: 'no_lesson' };
    const candidates = [...lesson.students.values()]
      .filter((student) => this.isConnected(student.ref) && (!fromHands || student.hand))
      .map((student) => student.ref);
    if (candidates.length === 0) return { ok: false, error: 'no_candidates' };
    const ref = candidates[this.random.int(candidates.length)]!;
    return this.decide((current, now) => current.pick(ref, now));
  }

  openBuzz(excludeWinners: boolean): HubResult {
    const settings = this.options.buzz ?? DEFAULT_BUZZ;
    const armDelayMs = settings.armMinMs + this.random.int(Math.max(1, settings.armMaxMs - settings.armMinMs + 1));
    const buzzId = newId('buz', this.random);
    return this.decide((lesson, now) =>
      lesson.openBuzz({ buzzId, armDelayMs, windowMs: settings.windowMs, excludeWinners }, now),
    );
  }

  cancelBuzz(): HubResult {
    return this.decide((lesson, now) => lesson.closeBuzz('cancelled', now));
  }

  startView(ref: StudentRef): HubResult {
    const viewId = newId('view', this.random);
    return this.decide((lesson, now) => lesson.startView(ref, viewId, now));
  }

  stopView(): HubResult {
    return this.decide((lesson, now) => lesson.stopView(now));
  }

  startShare(refs: readonly StudentRef[], anonymous: boolean, itemId?: string): HubResult {
    return this.decide((lesson, now) => lesson.startShare(refs, anonymous, itemId, now));
  }

  stopShare(): HubResult {
    return this.decide((lesson, now) => lesson.stopShare(now));
  }

  /** 投屏：把画布页面（或截屏）存成文件，学生端按地址取图。宽高是图片的像素（学生端只用来定比例）。 */
  setScene(image: Uint8Array, follow: boolean, size: { width: number; height: number }): HubResult {
    const extension = sniffImage(image);
    if (extension === undefined || size.width <= 0 || size.height <= 0) return { ok: false, error: 'bad_image' };
    const url = this.files.put(image, extension);
    const sceneId = newId('scn', this.random);
    return this.decide((lesson, now) =>
      lesson.setScene({ sceneId, kind: 'image', follow, width: size.width, height: size.height, image: { url } }, now),
    );
  }

  /** 停止投屏：学生端回到原来的页面。 */
  clearScene(): HubResult {
    const sceneId = newId('scn', this.random);
    return this.decide((lesson, now) =>
      lesson.setScene({ sceneId, kind: 'blank', follow: false, width: 1, height: 1 }, now),
    );
  }

  suggestPractice(kp: string, skill?: string, refs?: readonly StudentRef[]): HubResult {
    return this.decide((lesson, now) => lesson.suggestPractice(kp, skill, refs, now));
  }

  /** 老师确认第一次加入的学生（或同一座号换了设备）。 */
  confirmJoin(pendingId: string, accept: boolean): HubResult {
    const entry = this.pending.get(pendingId);
    if (entry === undefined) return { ok: false, error: 'pending_not_found' };
    this.pending.delete(pendingId);
    if (!entry.connection.open) {
      this.changed();
      return { ok: true };
    }
    if (!accept) {
      this.reply(entry.connection, entry.request, 'join.rejected', { reason: 'teacher_declined' });
      this.changed();
      return { ok: true };
    }
    const bindingKey = token(this.random, 32);
    this.classStore.bind({
      seat: entry.seat,
      installId: entry.request.body.installId,
      bindingKey,
      boundAt: this.clock(),
    });
    this.admit(entry.connection, entry.request, entry.seat, bindingKey);
    return { ok: true };
  }

  // ---------------------------------------------------------------------------
  // 学生端的帧
  // ---------------------------------------------------------------------------

  private onFrame(connection: Connection, frame: ClientFrame): void {
    if (frame.type === 'join.request') {
      this.handleJoin(connection, frame);
      return;
    }
    const lesson = this.lessonValue;
    const ref = connection.ref;
    if (lesson === undefined || ref === undefined || frame.lessonId !== lesson.lessonId) {
      this.replyError(connection, 'not_joined');
      return;
    }
    const now = this.clock();
    // 控制帧（resume、ack）不进有序流；数据帧按 seq 去重：已处理过的不再改状态
    if (frame.type === 'resume') {
      this.reply(connection, frame, 'snapshot', snapshotFor(lesson, ref, this.streams.current(ref), now));
      return;
    }
    if (frame.type === 'ack') return;
    if (frame.type === 'answer.submit') {
      // 作答按 submissionId 幂等，重发也要回 answer.ack（结果同第一次）
      const result = lesson.submit(ref, frame.body, frame.seq, now);
      this.markProcessed(ref, frame.seq);
      this.commit(result.events);
      this.reply(connection, frame, 'answer.ack', result.ack);
      return;
    }
    if (frame.seq <= (this.processedSeq.get(ref) ?? 0)) return;
    this.markProcessed(ref, frame.seq);
    switch (frame.type) {
      case 'item.shown':
        this.commit(lesson.shown(ref, frame.body.itemId, now));
        return;
      case 'presence.update':
        this.commit(lesson.presence(ref, frame.body.state, frame.body.page, now));
        return;
      case 'signal.set':
        this.commit(lesson.signal(ref, frame.body.signal, frame.body.on, now));
        return;
      case 'buzz.press':
        this.commit(lesson.buzzPress(ref, frame.body.buzzId, now).events);
        return;
      case 'view.frame':
        if ([...lesson.views.entries()].some(([viewId, who]) => viewId === frame.body.viewId && who === ref)) {
          this.options.onViewFrame?.(ref, frame.body);
        }
        return;
    }
  }

  private markProcessed(ref: StudentRef, seq: number): void {
    this.processedSeq.set(ref, Math.max(this.processedSeq.get(ref) ?? 0, seq));
  }

  private handleJoin(connection: Connection, request: JoinRequestFrame): void {
    const lesson = this.lessonValue;
    const reject = (
      reason: 'token_invalid' | 'lesson_ended' | 'seat_taken' | 'seat_unknown' | 'version_unsupported' | 'room_full',
    ) => this.reply(connection, request, 'join.rejected', { reason });
    if (lesson === undefined || lesson.ended) return reject('lesson_ended');
    if (request.lessonId !== lesson.lessonId || !sameText(request.body.joinToken, lesson.joinToken))
      return reject('token_invalid');
    if (!request.body.protocols.includes(1)) return reject('version_unsupported');

    if (request.body.bindingProof !== undefined) {
      const binding = this.classStore.bindingByInstall(request.body.installId);
      // 绑定丢了（名册改过、换了大屏）：让学生端重新报座号
      if (
        binding === undefined ||
        !sameText(bindingProof(binding.bindingKey, lesson.lessonId), request.body.bindingProof)
      ) {
        return reject('seat_unknown');
      }
      this.admit(connection, request, binding.seat, undefined);
      return;
    }

    const seat = normalizeSeat(request.body.seat ?? '');
    if (this.classStore.nameOf(seat) === undefined) return reject('seat_unknown');
    const joinedHere = [...lesson.students.values()].find((student) => student.seat === seat);
    if (
      joinedHere !== undefined &&
      joinedHere.installId !== request.body.installId &&
      this.isConnected(joinedHere.ref)
    ) {
      return reject('seat_taken');
    }
    if (lesson.students.size >= MAX_STUDENTS && joinedHere === undefined) return reject('room_full');
    // 同一台设备之前的等待作废，只留最新的
    for (const [id, entry] of this.pending)
      if (entry.request.body.installId === request.body.installId) this.pending.delete(id);
    const existing = this.classStore.bindingBySeat(seat);
    const pendingId = newId('pnd', this.random);
    this.pending.set(pendingId, {
      pendingId,
      seat,
      rebind: existing !== undefined && existing.installId !== request.body.installId,
      at: this.clock(),
      connection,
      request,
    });
    this.reply(connection, request, 'join.pending', { seat });
    this.changed();
  }

  /** 加入成功：分配（或沿用）本节的匿名代号，回快照。 */
  private admit(
    connection: Connection,
    request: JoinRequestFrame,
    seat: string,
    newBindingKey: string | undefined,
  ): void {
    const lesson = this.lessonValue!;
    const now = this.clock();
    const existing = [...lesson.students.values()].find((student) => student.seat === seat);
    const ref = existing?.ref ?? newId('stu', this.random);
    const decision = lesson.join(
      {
        ref,
        seat,
        installId: request.body.installId,
        platform: request.body.platform,
        appVersion: request.body.appVersion,
        focus: request.body.focus,
      },
      now,
    );
    if (!decision.ok) {
      this.reply(connection, request, 'join.rejected', {
        reason: decision.error === 'seat_taken' ? 'seat_taken' : 'lesson_ended',
      });
      return;
    }
    this.commit(decision.events);
    const previous = this.connections.get(ref);
    if (previous !== undefined && previous !== connection) previous.close(4000, 'replaced by a newer connection');
    for (const [httpToken, owner] of this.httpTokens) if (owner === ref) this.httpTokens.delete(httpToken);
    const httpToken = token(this.random);
    this.httpTokens.set(httpToken, ref);
    connection.ref = ref;
    connection.httpToken = httpToken;
    this.connections.set(ref, connection);
    if (!this.processedSeq.has(ref)) this.processedSeq.set(ref, lesson.students.get(ref)?.lastSeq ?? 0);
    this.reply(connection, request, 'join.accepted', {
      studentRef: ref,
      binding: newBindingKey === undefined ? 'existing' : 'created',
      ...(newBindingKey === undefined ? {} : { bindingKey: newBindingKey }),
      httpToken,
      snapshot: snapshotFor(lesson, ref, this.streams.current(ref), now),
    });
    this.changed();
  }

  private onClosed(connection: Connection): void {
    for (const [id, entry] of this.pending) if (entry.connection === connection) this.pending.delete(id);
    if (connection.ref !== undefined && this.connections.get(connection.ref) === connection) {
      this.connections.delete(connection.ref);
      if (connection.httpToken !== undefined) this.httpTokens.delete(connection.httpToken);
    }
    this.changed();
  }

  private serveFile(url: string, httpToken: string | undefined): FileResult {
    if (httpToken === undefined || !this.httpTokens.has(httpToken)) return 'unauthorized';
    return this.files.get(url) ?? 'not_found';
  }

  private acceptUpload(bytes: Buffer, httpToken: string | undefined): UploadResult {
    if (httpToken === undefined || !this.httpTokens.has(httpToken)) return 'unauthorized';
    const extension = sniffImage(bytes);
    if (extension === undefined) return 'bad_type';
    return { url: this.files.put(bytes, extension) };
  }

  // ---------------------------------------------------------------------------
  // 落盘、生效、发出
  // ---------------------------------------------------------------------------

  /** 依次做几个决定；任何一个失败就停下（前面成功的已经生效）。 */
  private decide(...steps: ((lesson: Lesson, now: number) => Decision)[]): HubResult {
    const lesson = this.lessonValue;
    if (lesson === undefined) return { ok: false, error: 'no_lesson' };
    for (const step of steps) {
      const decision = step(lesson, this.clock());
      if (!decision.ok) return { ok: false, error: decision.error };
      this.commit(decision.events);
    }
    return { ok: true };
  }

  /**
   * 事件马上在内存里生效（后面的决定才能看见，比如同一批里的重复提交照样去重），
   * 但要等 fsync 之后才发给学生（F 第 4 节"先落盘再发出"）。
   * 同一轮事件循环里的事件攒成一批，只 fsync 一次（组提交）：56 份作答同时到时不至于排队等 56 次 fsync。
   */
  private commit(events: readonly DomainEvent[]): void {
    const lesson = this.lessonValue;
    if (events.length === 0 || lesson === undefined) return;
    for (const event of events) {
      lesson.apply(event);
      this.unflushed.push(event);
      for (const out of project(lesson, event)) this.sendEvent(out);
      this.afterEvent(event);
    }
    this.scheduleFlush();
    this.changed();
  }

  private scheduleFlush(): void {
    if (this.flushScheduled) return;
    this.flushScheduled = true;
    setImmediate(() => this.flush());
  }

  /** 落盘，再按顺序发出这一批的帧。 */
  private flush(): void {
    this.flushScheduled = false;
    if (this.unflushed.length > 0) {
      const batch = this.unflushed;
      this.unflushed = [];
      this.log?.append(batch);
    }
    const outgoing = this.outgoing;
    this.outgoing = [];
    for (const { connection, frame } of outgoing) this.send(connection, frame);
  }

  private enqueue(connection: Connection, frame: HubFrame): void {
    this.outgoing.push({ connection, frame });
    this.scheduleFlush();
  }

  private sendEvent(out: Outbound): void {
    const rev = this.streams.next(out.to);
    const connection = this.connections.get(out.to);
    if (connection === undefined || !connection.open) return;
    const ack = this.processedSeq.get(out.to) ?? 0;
    this.enqueue(connection, {
      v: 1,
      type: out.type,
      id: ulid(this.clock(), this.random),
      lessonId: this.lessonValue!.lessonId,
      rev,
      ...(ack > 0 ? { ack } : {}),
      sentAt: iso(this.clock()),
      body: out.body,
    } as HubFrame);
  }

  private reply<T extends HubReplyFrame['type']>(
    connection: Connection,
    request: ClientFrame,
    type: T,
    body: Extract<HubReplyFrame, { type: T }>['body'],
  ): void {
    const ref = connection.ref;
    const ack = ref === undefined ? request.seq : Math.max(this.processedSeq.get(ref) ?? 0, request.seq);
    this.enqueue(connection, {
      v: 1,
      type,
      id: ulid(this.clock(), this.random),
      lessonId: this.lessonValue?.lessonId ?? request.lessonId,
      ack,
      sentAt: iso(this.clock()),
      body,
    } as HubFrame);
  }

  private replyError(
    connection: Connection,
    code: 'bad_frame' | 'unsupported_version' | 'rate_limited' | 'not_joined',
    detail?: string,
  ): void {
    const lessonId = this.lessonValue?.lessonId;
    if (lessonId === undefined) {
      connection.close(4001, 'no lesson');
      return;
    }
    this.enqueue(connection, {
      v: 1,
      type: 'error',
      id: ulid(this.clock(), this.random),
      lessonId,
      sentAt: iso(this.clock()),
      body: { code, ...(detail === undefined ? {} : { message: detail.slice(0, 200) }) },
    });
  }

  private send(connection: Connection, frame: HubFrame): void {
    if (this.options.selfCheck === true) {
      const problem = this.options.validator.checkHubFrame(frame);
      if (problem !== undefined) throw new Error(`中枢要发出不合规的帧 ${frame.type}：${problem}`);
    }
    connection.send(frame);
  }

  private afterEvent(event: DomainEvent): void {
    switch (event.t) {
      case 'item.opened':
        if (event.timerMs !== undefined) this.scheduleItemTimer(event.item.itemId, event.at + event.timerMs);
        return;
      case 'item.closed':
      case 'item.voided': {
        const timer = this.itemTimers.get(event.itemId);
        if (timer !== undefined) clearTimeout(timer);
        this.itemTimers.delete(event.itemId);
        return;
      }
      case 'buzz.opened':
        this.scheduleBuzzTimer(event.closesAt);
        return;
      case 'buzz.closed':
      case 'lesson.ended':
        if (this.buzzTimer !== undefined) clearTimeout(this.buzzTimer);
        this.buzzTimer = undefined;
        return;
      default:
        return;
    }
  }

  /** 倒计时到点自动收卷（D 的 US-5）。 */
  private scheduleItemTimer(itemId: string, endsAt: number | undefined): void {
    if (endsAt === undefined) return;
    const timer = setTimeout(
      () => {
        this.itemTimers.delete(itemId);
        if (this.lessonValue?.items.get(itemId)?.status === 'open') this.closeItems([itemId]);
      },
      Math.max(0, endsAt - this.clock()),
    );
    timer.unref();
    this.itemTimers.set(itemId, timer);
  }

  /** 亮起后 windowMs 没人抢就结束（D 的 US-16）。 */
  private scheduleBuzzTimer(closesAt: number): void {
    if (this.buzzTimer !== undefined) clearTimeout(this.buzzTimer);
    this.buzzTimer = setTimeout(
      () => {
        this.buzzTimer = undefined;
        if (this.lessonValue?.activeBuzz() !== undefined) this.decide((lesson, now) => lesson.closeBuzz('none', now));
      },
      Math.max(0, closesAt - this.clock()),
    );
    this.buzzTimer.unref();
  }

  private async judgeOnline(key: AnswerKey, answers: readonly Answer[]): Promise<ReadonlyMap<string, boolean>> {
    const judge = this.options.onlineJudge;
    if (judge === undefined) return new Map();
    const texts = new Set<string>();
    for (const answer of answers) {
      if (judgeAnswer(key, answer) !== 'online') continue;
      const text = answerText(answer);
      if (text !== undefined) texts.add(text);
    }
    if (texts.size === 0) return new Map();
    try {
      return await judge(key, [...texts]);
    } catch {
      // 断网或网关出错：判不了的记 null，老师之后可以改判（D 第 6 节）
      return new Map();
    }
  }

  private changed(): void {
    this.options.onChange?.();
  }
}
