import { app, clipboard, desktopCapturer, nativeImage, screen, shell, systemPreferences, type IpcMain } from 'electron';
import { capturePixels, type CaptureSelection } from '../../shared/capture';
import { join } from 'node:path';
import { captureRegionForPlatform } from './region-capture-backend';
import { requestRegionCaptureAccess } from './region-capture';
import { assertCapturePlatform } from '../../shared/capture-platform';
import { PreparedStore } from './prepared-store';
import type { ItemPublic, ViewFrameBody } from '@aiclass/classroom-protocol';
import type { BoardView, StudentWorkFrame } from '../../shared/board-view';
import { parseCanvasImage } from '../../shared/canvas-inbox';
import { CanvasInbox } from './canvas-inbox';
import { ScreenProjection } from './screen-projection';
import { SystemTimer } from './system-timer';
import { parseCommand, type BoardCommand, type CommandResult, type ItemDraftInput } from '../../shared/commands';
import {
  IPC,
  IPC_EVENTS,
  parseBankQuery,
  type BankAnswer,
  type CaptureAnswer,
  type CaptureResult,
} from '../../shared/ipc-contract';
import { prepareBankItems } from '../gateway/bank';
import { GatewayClient, GatewayError, normalizeGatewayUrl } from '../gateway/client';
import { ARCHIVE_IMAGE, ARCHIVE_LESSON_ID, ExerciseArchiveSync } from '../gateway/exercise-archive';
import { GatewaySettingsStore } from '../gateway/settings';
import { handleTrusted } from '../ipc';
import { EventLog } from '../hub/store/event-log';
import { planRosterAddition } from '../../shared/roster-input';
import { HubService, type HubResult, type ItemDraft, type OnlineJudge } from '../hub/service';
import { ProtocolValidator } from '../hub/protocol-validator';
import type { SecretBox } from '../hub/store/secure-file';
import { buildBoardView, buildReport } from '../hub/view-model';
import type { BoardWindows } from './windows';

const VIEW_PUSH_MS = 100;

function macCaptureHelper(): string {
  return app.isPackaged
    ? join(process.resourcesPath, 'native/screen-capture')
    : join(__dirname, '../native/screen-capture');
}

const ERROR_TEXT: Readonly<Record<string, string>> = {
  no_lesson: '还没上课',
  lesson_running: '已经在上课',
  lesson_ended: '这节课已经下课',
  roster_empty: '先导入名册',
  item_open: '有题正在作答，先收卷',
  item_not_open: '没有开着的题',
  item_not_closed: '先收卷再揭晓',
  item_not_revealed: '揭晓后才能改判',
  buzz_active: '抢答还没结束',
  nobody_eligible: '没有可以参加抢答的学生',
  no_candidates: '没有在线的学生',
  bad_item: '题目或答案不完整',
  bad_key: '答案和题型对不上',
  bad_share: '一次投 1～4 份',
  bad_image: '图片不能用',
  student_not_joined: '这个学生不在课上',
  pending_not_found: '这个请求已经失效',
  storage_unavailable: '暂时无法保存设备绑定，请重试',
};

function result(value: HubResult): CommandResult {
  return value.ok ? { ok: true } : { ok: false, error: ERROR_TEXT[value.error] ?? value.error };
}

export function toItemDraft(input: ItemDraftInput): ItemDraft {
  const item: Omit<ItemPublic, 'itemId'> = {
    kind: input.kind,
    source: input.source,
    ...(input.printedNumber === undefined ? {} : { printedNumber: input.printedNumber }),
    problem: {
      id: input.problemId,
      type: input.problemType,
      stem: input.stem,
      options: input.options.map((option) => ({ key: option.key, text: option.text })),
      figures: input.figureUrls.map((url, index) => ({ id: `fig${index + 1}`, url })),
    },
    kp: [...input.kp],
    difficulty: input.difficulty,
    aiGenerated: input.aiGenerated,
  };
  return { item, key: input.key, ...(input.solution === undefined ? {} : { solution: input.solution }) };
}

export interface ControllerOptions {
  readonly dataDir: string;
  readonly box: SecretBox;
  readonly windows: BoardWindows;
  readonly selfCheck: boolean;
  readonly onlineJudge?: OnlineJudge;
  readonly port?: number;
  readonly host?: string;
  readonly addresses?: readonly string[];
}

export class BoardController {
  readonly hub: HubService;
  private readonly options: ControllerOptions;
  private readonly timer: SystemTimer;
  private readonly prepared: PreparedStore;
  private readonly gatewayStore: GatewaySettingsStore;
  private readonly archive: ExerciseArchiveSync;
  private readonly canvasInbox = new CanvasInbox();
  private readonly projection: ScreenProjection;
  private projectionError: string | null = null;
  private resumable: boolean;
  private lastCapture: BoardView['lastCapture'] = null;
  private practiceLibraryRevision = 0;
  private captureEditor: NonNullable<BoardView['captureEditor']> | null = null;
  private captureEditorSequence = 0;
  private captureKind: import('@aiclass/classroom-protocol').ItemKind = 'choice';
  private capturing = false;
  private requestingCaptureAccess = false;
  private captureDisplayId: number | undefined;
  private captureAbort: AbortController | undefined;
  private readonly preparedValidator = new ProtocolValidator();
  private captureSelected: ((result: CaptureResult | null) => void) | undefined;
  private discoveryTimer: NodeJS.Timeout | undefined;
  private discoveryBusy = false;
  private viewTimer: NodeJS.Timeout | undefined;
  private closing = false;
  private readonly commandsInFlight = new Set<Promise<CommandResult>>();
  private readonly strokes = new Map<string, Map<string, { color: number; width: number; points: number[] }>>();

  private constructor(
    hub: HubService,
    options: ControllerOptions,
    timer: SystemTimer,
    prepared: PreparedStore,
    gatewayStore: GatewaySettingsStore,
  ) {
    this.hub = hub;
    this.options = options;
    this.timer = timer;
    this.prepared = prepared;
    this.gatewayStore = gatewayStore;
    this.archive = new ExerciseArchiveSync(options.dataDir, options.box, hub.files, () => gatewayStore.settings);
    this.resumable = EventLog.unfinished(options.dataDir).length > 0;
    this.projection = new ScreenProjection({
      lesson: () => (this.hub.lesson?.ended === false ? this.hub.lesson.lessonId : undefined),
      capture: (displayId) => this.captureScreen(displayId),
      publish: (frame) => result(this.hub.setScene(frame.bytes, true, frame)),
      failed: (message) => {
        if (this.hub.lesson !== undefined && !this.hub.lesson.ended) this.hub.clearScene();
        this.projectionError = message;
        this.scheduleView();
        console.error('[screen projection]', message);
      },
    });
  }

  static async create(options: ControllerOptions): Promise<BoardController> {
    const [timer, prepared, gatewayStore] = await Promise.all([
      SystemTimer.open(options.dataDir, options.box),
      PreparedStore.open(options.dataDir, options.box),
      GatewaySettingsStore.open(options.dataDir, options.box),
    ]);
    const holder: { controller?: BoardController } = {};
    const hub = await HubService.start({
      paths: { root: options.dataDir },
      box: options.box,
      validator: new ProtocolValidator(),
      selfCheck: options.selfCheck,
      ...(options.port === undefined ? {} : { port: options.port }),
      ...(options.host === undefined ? {} : { host: options.host }),
      ...(options.addresses === undefined ? {} : { addresses: () => [...options.addresses!] }),
      ...(options.onlineJudge === undefined ? {} : { onlineJudge: options.onlineJudge }),
      onChange: () => holder.controller?.hubChanged(),
      onViewFrame: (ref, body) => holder.controller?.pushStudentWork(ref, body),
    });
    const controller = new BoardController(hub, options, timer, prepared, gatewayStore);
    holder.controller = controller;
    try {
      await controller.enterDefaultLesson();
    } catch (error) {
      await controller.close();
      throw error;
    }
    options.windows.onChange((immediate) => {
      if (controller.lastCapture && !options.windows.selectingScreen) controller.cancelCapture();
      if (controller.captureEditor && !options.windows.captureEditorVisible) controller.closeCaptureEditor();
      if (immediate) controller.publishView();
      else controller.scheduleView();
    });
    controller.discoveryTimer = setInterval(() => {
      void controller.refreshClass();
    }, 15_000);
    controller.discoveryTimer.unref();
    return holder.controller;
  }

  view(senderId?: number): BoardView {
    const settings = this.gatewayStore.settings;
    const gateway = settings === undefined ? null : { url: settings.url };
    return {
      ...buildBoardView(this.hub, Date.now(), this.resumable, this.lastCapture, gateway),
      window: this.options.windows.state(senderId),
      captureEditor: this.captureEditor,
      projection: { displayId: this.projection.displayId ?? null, error: this.projectionError },
      timer: this.timer.state,
      prepared:
        ['capture', 'capture-editor'].includes(this.options.windows.kindFor(senderId)) && this.lastCapture?.folderId
          ? this.prepared.folder(this.lastCapture.folderId)
          : this.prepared.state,
      preparation: this.prepared.index,
      practiceLibraryRevision: this.practiceLibraryRevision,
    };
  }

  private hubChanged(): void {
    this.archive.observe(this.hub.lesson, this.hub.classStore.roster);
    this.scheduleView();
  }

  register(ipcMain: Pick<IpcMain, 'handle'>, allowedOrigins: readonly string[]): void {
    handleTrusted(ipcMain, IPC.getView, allowedOrigins, (_args, event) => this.view(event.sender.id));
    handleTrusted(ipcMain, IPC.command, allowedOrigins, async ([value], event) => {
      const command = parseCommand(value);
      if (command === undefined) return { ok: false, error: '命令格式不对' };
      if (this.closing) return { ok: false, error: '大屏端正在关闭' };
      const operation = this.run(command, event.sender.id);
      this.commandsInFlight.add(operation);
      try {
        return await operation;
      } finally {
        this.commandsInFlight.delete(operation);
      }
    });
    handleTrusted(ipcMain, IPC.capture, allowedOrigins, ([quick, batch], event) =>
      this.capture(event.sender.id, quick !== false, batch === true),
    );
    handleTrusted(ipcMain, IPC.imagePreview, allowedOrigins, async ([url]) => {
      if (typeof url === 'string' && url.startsWith('/archive/')) {
        const name = ARCHIVE_IMAGE.exec(url.slice('/archive'.length))?.[1];
        if (!name) throw new Error('图片无法读取');
        const response = await this.gatewayClient().archiveFigure(name);
        const mime = response.headers.get('Content-Type');
        if (!mime || !/^image\/(png|jpeg|webp)$/.test(mime)) throw new Error('图片无法读取');
        const bytes = Buffer.from(await response.arrayBuffer());
        if (bytes.length > 32 * 1024 * 1024) throw new Error('图片无法读取');
        return `data:${mime};base64,${bytes.toString('base64')}`;
      }
      const file = typeof url === 'string' ? await this.hub.files.getAsync(url) : undefined;
      if (!file || file.bytes.length > 32 * 1024 * 1024) throw new Error('图片无法读取');
      return `data:${file.mime};base64,${file.bytes.toString('base64')}`;
    });
    handleTrusted(ipcMain, IPC.captureCrop, allowedOrigins, async ([source, selection], event) => {
      if (
        this.options.windows.kindFor(event.sender.id) !== 'capture' ||
        typeof source !== 'object' ||
        source === null ||
        !this.lastCapture ||
        (source as { at?: unknown }).at !== this.lastCapture.at ||
        this.captureDisplayId === undefined
      )
        throw new Error('选区已失效，请重新截题');
      if (this.capturing || this.captureEditor) throw new Error('正在截取选区');
      const session = this.lastCapture;
      const displayId = this.captureDisplayId;
      const display = screen.getAllDisplays().find((item) => item.id === displayId);
      if (
        !display ||
        !capturePixels(selection, display.size.width * display.scaleFactor, display.size.height * display.scaleFactor)
      )
        throw new Error('选区太小或超出屏幕，请重新框选');
      this.capturing = true;
      const pixels = capturePixels(
        selection,
        display.size.width * display.scaleFactor,
        display.size.height * display.scaleFactor,
      )!;
      const editor =
        session.purpose === 'quick'
          ? {
              at: (this.captureEditorSequence = Math.max(Date.now(), this.captureEditorSequence + 1)),
              kind: this.captureKind,
              width: pixels.width,
              height: pixels.height,
              image: null,
              error: null,
            }
          : null;
      if (editor) {
        this.captureEditor = editor;
        this.options.windows.openCaptureEditor(selection as CaptureSelection);
        this.publishView();
      }
      const abort = new AbortController();
      this.captureAbort = abort;
      const collect = async () => {
        try {
          const bytes = await captureRegionForPlatform({
            platform: process.platform,
            systemVersion: process.getSystemVersion(),
            display,
            region: selection as CaptureSelection,
            signal: abort.signal,
            helper: macCaptureHelper(),
            excludedPid: process.pid,
            windows: {
              excluded: () => this.options.windows.captureExcluded,
              sources: (options) => desktopCapturer.getSources(options),
            },
          });
          if (this.lastCapture !== session || (editor && this.captureEditor !== editor))
            throw new Error('选区已失效，请重新截题');
          const image = nativeImage.createFromBuffer(bytes);
          if (image.isEmpty()) throw new Error('截屏结果无法读取，请重新框选');
          const url = await this.hub.files.putAsync(bytes, 'png');
          if (this.lastCapture !== session || (editor && this.captureEditor !== editor))
            throw new Error('选区已失效，请重新截题');
          const result = { url, ...image.getSize() };
          if (editor) {
            this.captureEditor = { ...editor, image: result };
            this.publishView();
          }
          this.captureSelected?.(result);
          this.captureSelected = undefined;
          return result;
        } catch (error) {
          if (editor && this.captureEditor === editor) {
            this.captureEditor = {
              ...editor,
              error: error instanceof Error ? error.message : '截图未能读取，请重新框选',
            };
            this.publishView();
          }
          throw error;
        } finally {
          if (this.captureAbort === abort) {
            this.captureAbort = undefined;
            this.capturing = false;
          }
        }
      };
      if (editor) {
        void collect().catch((error: unknown) => console.warn('[capture editor]', error));
        return null;
      }
      return collect();
    });
    handleTrusted(ipcMain, IPC.report, allowedOrigins, () => buildReport(this.hub));
    handleTrusted(ipcMain, IPC.archiveIndex, allowedOrigins, ([offset]) => {
      if (typeof offset !== 'number' || !Number.isSafeInteger(offset) || offset < 0) throw new Error('无效的历史页码');
      return this.gatewayClient().archiveIndex(offset);
    });
    handleTrusted(ipcMain, IPC.archivedLesson, allowedOrigins, async ([lessonId]) => {
      if (typeof lessonId !== 'string' || !ARCHIVE_LESSON_ID.test(lessonId)) throw new Error('无效的课堂编号');
      const lesson = await this.gatewayClient().archivedLesson(lessonId);
      return {
        ...lesson,
        items: lesson.items.map((item) => ({
          ...item,
          figureUrls: item.figureUrls.flatMap((url) => {
            const match = ARCHIVE_IMAGE.exec(url);
            return match ? [`/archive${url}`] : [];
          }),
        })),
      };
    });
    handleTrusted(ipcMain, IPC.bank, allowedOrigins, ([value]) => this.bank(value));
    handleTrusted(ipcMain, IPC.canvasSend, allowedOrigins, ([scope, value]) => {
      this.canvasInbox.sync(this.hub.lesson?.lessonId ?? 'scratch');
      const image = parseCanvasImage(value);
      if (typeof scope !== 'string' || image === undefined || !this.canvasInbox.send(scope, image))
        return { ok: false, error: '画布投递失败：课堂已切换或待处理内容过多' };
      this.options.windows.open('canvas');
      for (const window of this.options.windows.all()) window.webContents.send(IPC_EVENTS.canvasInbox, scope);
      return { ok: true };
    });
    handleTrusted(ipcMain, IPC.canvasInbox, allowedOrigins, ([scope], event) => {
      this.canvasInbox.sync(this.hub.lesson?.lessonId ?? 'scratch');
      return this.options.windows.kindFor(event.sender.id) === 'canvas' && typeof scope === 'string'
        ? this.canvasInbox.read(scope)
        : [];
    });
    handleTrusted(ipcMain, IPC.canvasAck, allowedOrigins, ([scope, ids], event) => {
      if (
        this.options.windows.kindFor(event.sender.id) === 'canvas' &&
        typeof scope === 'string' &&
        Array.isArray(ids) &&
        ids.length <= 16 &&
        ids.every((id) => typeof id === 'string')
      )
        this.canvasInbox.ack(scope, ids);
    });
  }

  private async run(command: BoardCommand, senderId?: number): Promise<CommandResult> {
    const hub = this.hub;
    switch (command.c) {
      case 'prepared.review':
        this.practiceLibraryRevision++;
        this.cancelCapture();
        this.options.windows.open('practice');
        return { ok: true };
      case 'prepared.create':
      case 'prepared.select':
      case 'prepared.rename':
      case 'prepared.delete': {
        try {
          if (command.c === 'prepared.create') await this.prepared.create(command.name);
          if (command.c === 'prepared.select') {
            const capture = this.options.windows.kindFor(senderId) === 'capture' ? this.lastCapture : null;
            await this.prepared.select(command.folderId);
            if (capture && this.lastCapture === capture) {
              this.captureAbort?.abort();
              this.lastCapture = {
                ...this.lastCapture,
                folderId: command.folderId,
                at: Math.max(Date.now(), this.lastCapture.at + 1),
              };
            }
          }
          if (command.c === 'prepared.rename') await this.prepared.rename(command.folderId, command.name);
          if (command.c === 'prepared.delete') {
            await this.prepared.delete(command.folderId);
            if (this.lastCapture?.folderId === command.folderId) this.cancelCapture();
          }
          this.publishView();
          return { ok: true };
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '文件夹操作失败' };
        }
      }
      case 'prepared.save': {
        const editingCapture = this.options.windows.kindFor(senderId) === 'capture-editor' ? this.captureEditor : null;
        if (
          command.at !== undefined &&
          (!['capture', 'capture-editor'].includes(this.options.windows.kindFor(senderId)) ||
            (this.options.windows.kindFor(senderId) === 'capture-editor' && !this.captureEditor?.image) ||
            this.lastCapture?.at !== command.at ||
            this.lastCapture.purpose !== 'quick')
        )
          return { ok: false, error: '备题窗口已更新，请重新打开' };
        for (const input of command.value.drafts) {
          const draft = toItemDraft(input);
          if (
            this.preparedValidator.checkDefinition('ItemPublic', { ...draft.item, itemId: 'itm_prepared' }) !==
              undefined ||
            this.preparedValidator.checkDefinition('AnswerKey', input.key) !== undefined
          )
            return { ok: false, error: '题目或答案格式有误' };
          for (const url of input.figureUrls)
            if (!(await this.hub.files.hasAsync(url))) return { ok: false, error: '备题图片已丢失，请重新截题' };
        }
        if (
          (command.at !== undefined && this.lastCapture?.at !== command.at) ||
          (editingCapture && this.captureEditor !== editingCapture)
        )
          return { ok: false, error: '备题窗口已更新，请重新打开' };
        try {
          await this.prepared.save(command.value, command.folderId ?? this.lastCapture?.folderId, command.revision);
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '备课未能保存，请重试' };
        }
        if (this.options.windows.kindFor(senderId) === 'capture-editor')
          this.captureKind = command.value.drafts.at(-1)?.kind ?? this.captureKind;
        this.publishView();
        return { ok: true };
      }
      case 'prepared.publish': {
        let prepared: ReturnType<PreparedStore['folder']>;
        try {
          prepared = this.prepared.folder(command.folderId);
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '备课文件夹无法读取' };
        }
        if (!prepared.drafts.length) return { ok: false, error: '请先添加题目' };
        if (!hub.lesson || hub.lesson.ended) {
          if (!command.startLesson) return { ok: false, error: '当前不在课堂，请先上课再开始练习' };
          await this.enterDefaultLesson();
        }
        const sent = result(
          hub.openItems(prepared.drafts.map(toItemDraft), {
            exerciseTitle: prepared.name,
            allowChange: prepared.allowChange,
            ...(prepared.timerSeconds === null ? {} : { timerMs: prepared.timerSeconds * 1000 }),
          }),
        );
        if (sent.ok) this.options.windows.open('practice');
        return sent;
      }
      case 'capture.editor.size':
        if (this.options.windows.kindFor(senderId) !== 'capture-editor' || this.captureEditor?.at !== command.at)
          return { ok: false, error: '截图设置已更新' };
        return this.options.windows.sizeCaptureEditor(command.width, command.height)
          ? { ok: true }
          : { ok: false, error: '截图设置尺寸已更新' };
      case 'capture.editor.close':
        if (this.options.windows.kindFor(senderId) !== 'capture-editor' || this.captureEditor?.at !== command.at)
          return { ok: false, error: '截图设置已更新' };
        this.closeCaptureEditor();
        return { ok: true };
      case 'capture.ready':
        if (this.options.windows.kindFor(senderId) !== 'capture' || this.lastCapture?.at !== command.at)
          return { ok: false, error: '截图已更新' };
        this.options.windows.revealCapture();
        return { ok: true };
      case 'capture.finish':
        if (this.options.windows.kindFor(senderId) !== 'capture') return { ok: false, error: '请从截题窗口操作' };
        this.cancelCapture();
        return { ok: true };
      case 'class.select': {
        try {
          const found = (await this.gatewayClient().classes()).find(
            (group) =>
              group.school === command.school && group.grade === command.grade && group.className === command.className,
          );
          if (found === undefined) return { ok: false, error: '这个班暂时没有在线学生' };
          await hub.setRoster(() => {
            const lesson = hub.lesson;
            if (lesson !== undefined && !lesson.ended && (lesson.students.size > 0 || lesson.items.size > 0))
              throw new Error('当前课堂已有学生或练习，下课后再切换班级');
            return {
              school: found.school,
              grade: found.grade,
              className: found.className,
              students: found.students,
            };
          });
          return { ok: true };
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '发现班级失败' };
        }
      }
      case 'roster.set': {
        try {
          await hub.setRoster((roster) => {
            const addition = planRosterAddition(command.text, roster.students);
            if ('error' in addition) throw new Error(addition.error);
            if (addition.students.length === 0) return undefined;
            return {
              ...roster,
              className: command.className ?? roster.className,
              students: [...roster.students, ...addition.students].sort((a, b) => Number(a.seat) - Number(b.seat)),
            };
          });
        } catch (error) {
          return { ok: false, error: (error as Error).message };
        }
        return { ok: true };
      }
      case 'lesson.start': {
        const started = result(hub.startLesson(command.title));
        if (started.ok) {
          this.resumable = false;
          this.syncTimerToLesson();
          this.cancelCapture();
          this.canvasInbox.sync(hub.lesson!.lessonId);
          void this.refreshClass();
        }
        return started;
      }
      case 'lesson.resume': {
        if (hub.lesson !== undefined && !hub.lesson.ended) return result({ ok: false, error: 'lesson_running' });
        if (!hub.resumeUnfinished()) return { ok: false, error: '没有可以接着上的课' };
        if (!this.timer.hasSaved && hub.lesson?.timer)
          await this.timer.adopt({ endsAt: hub.lesson.timer.endsAt, label: hub.lesson.timer.label ?? null });
        this.syncTimerToLesson();
        this.resumable = false;
        return { ok: true };
      }
      case 'lesson.end': {
        this.cancelCapture();
        this.projection.stop();
        this.projectionError = null;
        const link = hub.joinLink();
        const lesson = hub.lesson;
        const roster = hub.classStore.roster;
        const ended = result(hub.endLesson());
        if (
          ended.ok &&
          link !== undefined &&
          lesson !== undefined &&
          roster.school !== undefined &&
          roster.grade !== undefined
        ) {
          try {
            void this.gatewayClient()
              .publishRoom({
                roomId: lesson.lessonId,
                school: roster.school,
                grade: roster.grade,
                className: roster.className,
                link,
                active: false,
              })
              .catch((error: unknown) => console.warn('[classroom discovery]', error));
          } catch {
            // Classroom discovery is optional when the gateway is unavailable.
          }
        }
        return ended;
      }
      case 'join.confirm':
        return result(await hub.confirmJoin(command.pendingId, command.accept));
      case 'join.copyLink': {
        const link = hub.joinLink();
        if (link === undefined) return { ok: false, error: '还没上课' };
        await clipboard.writeText(link);
        return { ok: true };
      }
      case 'items.open':
        return result(
          hub.openItems(command.drafts.map(toItemDraft), {
            allowChange: command.allowChange,
            ...(command.timerSeconds === null ? {} : { timerMs: command.timerSeconds * 1000 }),
          }),
        );
      case 'items.close':
        return result(hub.closeItems());
      case 'item.reveal':
        return result(await hub.reveal(command.itemId, command.countLate));
      case 'item.correct':
        return result(await hub.correct(command.itemId, command.key));
      case 'item.void':
        return result(hub.voidItem(command.itemId, command.reason));
      case 'focus.set':
        return result(hub.setFocus(command.mode, command.message ?? undefined));
      case 'timer.set':
      case 'timer.pause':
      case 'timer.resume': {
        if (command.c === 'timer.set') await this.timer.set(command.seconds, command.label);
        else if (command.c === 'timer.pause') await this.timer.pause();
        else await this.timer.resume();
        if (hub.lesson !== undefined && !hub.lesson.ended) this.syncTimerToLesson();
        this.publishView();
        return { ok: true };
      }
      case 'pick':
        return result(hub.pickRandom(command.fromHands));
      case 'buzz.open':
        return result(hub.openBuzz(command.excludeWinners));
      case 'buzz.cancel':
        return result(hub.cancelBuzz());
      case 'view.start':
        this.strokes.clear();
        return result(hub.startView(command.ref));
      case 'view.stop':
        this.strokes.clear();
        return result(hub.stopView());
      case 'share.start':
        return result(hub.startShare(command.refs, command.anonymous));
      case 'share.stop':
        return result(hub.stopShare());
      case 'practice.suggest':
        return result(hub.suggestPractice(command.kp));
      case 'screen.start': {
        if (!['toolbar', 'toolbar-panel'].includes(this.options.windows.kindFor(senderId)))
          return { ok: false, error: '请从系统控制条启动投屏' };
        this.projectionError = null;
        return this.projection.start(this.options.windows.displayFor(senderId).id);
      }
      case 'scene.clear':
        this.projection.stop();
        this.projectionError = null;
        return result(hub.clearScene());
      case 'gateway.set': {
        const url = normalizeGatewayUrl(command.url);
        if (url === undefined) return { ok: false, error: '网关地址不对（要 http:// 或 https:// 开头）' };
        await this.gatewayStore.write({ url, token: command.token.trim() });
        this.archive.sync();
        this.scheduleView();
        return { ok: true };
      }
      case 'app.quit':
        if (hub.lesson !== undefined && !hub.lesson.ended) return { ok: false, error: '先下课再退出' };
        this.options.windows.prepareToQuit();
        setImmediate(() => app.quit());
        return { ok: true };
      case 'window.toggle':
        this.options.windows.toggle(command.kind);
        return { ok: true };
      case 'window.open':
        this.options.windows.open(command.kind);
        return { ok: true };
      case 'window.hide':
        this.options.windows.hide(senderId);
        return { ok: true };
      case 'window.return':
        this.options.windows.returnToCourseware();
        return { ok: true };
      case 'window.arrange':
        this.options.windows.arrange();
        return { ok: true };
      case 'window.place':
        this.options.windows.place(command.side, senderId);
        return { ok: true };
      case 'window.toolbar':
        this.options.windows.foldToolbar(command.folded);
        return { ok: true };
      case 'window.toolbar.orientation':
        this.options.windows.orientToolbar(command.orientation);
        return { ok: true };
      case 'window.anchor':
        this.options.windows.anchorToolbar(command.anchor);
        return { ok: true };
      case 'window.panel':
        if (['toolbar', 'toolbar-panel'].includes(this.options.windows.kindFor(senderId)))
          this.options.windows.expandToolbar(command.open, command.panel, command.anchor);
        return { ok: true };
      case 'window.panel.size':
        return this.options.windows.sizeToolbarPanel(command.panel, command.width, command.height, senderId)
          ? { ok: true }
          : { ok: false, error: '窗口布局已更新' };
      case 'window.move':
        return this.options.windows.moveToDisplay(command.displayId, senderId)
          ? { ok: true }
          : { ok: false, error: '这块屏幕已断开' };
      case 'window.mode':
        this.options.windows.setMode(command.mode, senderId);
        return { ok: true };
    }
  }

  private async bank(value: unknown): Promise<BankAnswer> {
    const query = parseBankQuery(value);
    if (query === undefined) return { ok: false, error: '查询格式不对' };
    try {
      const client = this.gatewayClient();
      switch (query.q) {
        case 'classes':
          return { ok: true, q: 'classes', classes: await client.classes() };
        case 'kps':
          return { ok: true, q: 'kps', kps: await client.kps() };
        case 'list': {
          const { total, problems } = await client.problems(query.kp, query.type, query.offset, 20);
          return {
            ok: true,
            q: 'list',
            total,
            problems: problems.map((problem) => ({
              id: problem.id,
              type: problem.type,
              stem: problem.stem,
              options: problem.options,
              figures: problem.figures.length,
            })),
          };
        }
        case 'prepare': {
          const prepared = await prepareBankItems(client, query.ids, (bytes, extension) =>
            this.hub.files.put(bytes, extension),
          );
          return { ok: true, q: 'prepare', drafts: prepared.drafts, failed: prepared.failed };
        }
      }
    } catch (error) {
      return { ok: false, error: error instanceof GatewayError ? error.message : '题库出错了' };
    }
  }

  private async captureScreen(displayId: number) {
    if (
      process.platform === 'darwin' &&
      ['denied', 'restricted'].includes(systemPreferences.getMediaAccessStatus('screen'))
    )
      throw new Error('请在系统设置中允许屏幕录制，然后重新打开大屏端');
    const display = screen.getAllDisplays().find((item) => item.id === displayId);
    if (display === undefined) throw new Error('来源显示器已断开');
    const width = 1600;
    const sources = await desktopCapturer.getSources({
      types: ['screen'],
      thumbnailSize: { width, height: Math.round((width * display.size.height) / display.size.width) },
    });
    const image = sources.find((source) => source.display_id === String(displayId))?.thumbnail;
    if (image === undefined || image.isEmpty()) throw new Error('无法读取当前屏幕，请检查屏幕录制权限');
    return { bytes: new Uint8Array(image.toPNG()), ...image.getSize() };
  }

  private closeCaptureEditor(): void {
    this.captureEditor = null;
    const abort = this.captureAbort;
    this.captureAbort = undefined;
    this.capturing = false;
    abort?.abort();
    this.options.windows.hideCaptureEditor();
    this.publishView();
  }
  private cancelCapture(): void {
    const abort = this.captureAbort;
    this.captureAbort = undefined;
    this.capturing = false;
    abort?.abort();
    this.lastCapture = null;
    this.captureEditor = null;
    this.captureDisplayId = undefined;
    this.captureSelected?.(null);
    this.captureSelected = undefined;
    this.options.windows.finishCapture();
    this.publishView();
  }
  private async enterDefaultLesson(): Promise<void> {
    if (this.hub.lesson && !this.hub.lesson.ended) return;
    if (!this.hub.resumeUnfinished()) this.hub.startLesson();
    if (!this.timer.hasSaved && this.hub.lesson?.timer)
      await this.timer.adopt({ endsAt: this.hub.lesson.timer.endsAt, label: this.hub.lesson.timer.label ?? null });
    this.resumable = false;
    this.syncTimerToLesson();
    this.canvasInbox.sync(this.hub.lesson!.lessonId);
  }

  private async capture(senderId: number, quick: boolean, batch: boolean): Promise<CaptureAnswer> {
    if (this.capturing || this.requestingCaptureAccess || this.closing) return { ok: true, image: null };
    try {
      assertCapturePlatform(process.platform, process.getSystemVersion());
      if (process.platform === 'darwin') {
        this.requestingCaptureAccess = true;
        const granted = await requestRegionCaptureAccess(macCaptureHelper());
        if (this.closing) return { ok: true, image: null };
        if (!granted) {
          try {
            await shell.openExternal('x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture');
            return { ok: true, image: null };
          } catch {
            return {
              ok: false,
              error: '无法打开系统设置。请在「隐私与安全性 → 屏幕与系统音频录制」中允许截图。',
            };
          }
        }
      }
    } catch (error) {
      if (!(error instanceof Error)) throw error;
      return { ok: false, error: error.message };
    } finally {
      this.requestingCaptureAccess = false;
    }
    const display = this.options.windows.displayFor(senderId);
    this.captureSelected?.(null);
    const selection = new Promise<CaptureResult | null>((resolve) => {
      this.captureSelected = resolve;
    });
    this.captureDisplayId = display.id;
    this.lastCapture = {
      at: Math.max(Date.now(), (this.lastCapture?.at ?? 0) + 1),
      purpose: quick ? 'quick' : 'image',
      ...(quick && batch ? { batch: true } : {}),
      review: false,
      folderId: this.prepared.index.activeId,
    };
    try {
      this.options.windows.beginCapture(display.id);
      this.publishView();
    } catch (error) {
      this.cancelCapture();
      throw error;
    }
    return { ok: true, image: await selection };
  }

  private gatewayClient(): GatewayClient {
    const settings =
      this.gatewayStore.settings ?? (this.options.selfCheck ? { url: 'http://localhost:8787', token: '' } : undefined);
    if (settings === undefined) throw new GatewayError('先连接课堂网关');
    return new GatewayClient(settings);
  }

  private async refreshClass(): Promise<void> {
    if (this.closing || this.discoveryBusy) return;
    const roster = this.hub.classStore.roster;
    const lesson = this.hub.lesson;
    if (roster.school === undefined || roster.grade === undefined) return;
    this.discoveryBusy = true;
    try {
      const client = this.gatewayClient();
      const groups = await client.classes();
      if (this.closing) return;
      const found = groups.find(
        (group) =>
          group.school === roster.school && group.grade === roster.grade && group.className === roster.className,
      );
      if (found !== undefined) {
        await this.hub.setRoster((current) => {
          if (
            current.school !== roster.school ||
            current.grade !== roster.grade ||
            current.className !== roster.className
          )
            return undefined;
          const members = new Map(current.students.map((student) => [student.seat, student]));
          for (const student of found.students) {
            const bound = this.hub.classStore.bindingBySeat(student.seat);
            if (bound === undefined || bound.installId === student.deviceId) members.set(student.seat, student);
          }
          return { ...current, students: [...members.values()].sort((a, b) => Number(a.seat) - Number(b.seat)) };
        });
      }
      const current = this.hub.classStore.roster;
      if (
        !this.closing &&
        lesson !== undefined &&
        this.hub.lesson === lesson &&
        current.school === roster.school &&
        current.grade === roster.grade &&
        current.className === roster.className
      ) {
        const link = this.hub.joinLink();
        if (link !== undefined)
          await client.publishRoom({
            roomId: lesson.lessonId,
            school: roster.school,
            grade: roster.grade,
            className: roster.className,
            link,
            active: !lesson.ended,
          });
      }
    } catch {
      // The next discovery poll retries without interrupting the local lesson.
    } finally {
      this.discoveryBusy = false;
    }
  }

  private syncTimerToLesson(): void {
    const remaining = this.timer.remaining();
    this.hub.setTimer(remaining !== null && remaining > 0 ? remaining : null, this.timer.state.label ?? undefined);
  }

  private scheduleView(): void {
    if (this.closing || this.viewTimer !== undefined) return;
    this.viewTimer = setTimeout(() => this.publishView(), VIEW_PUSH_MS);
  }

  private publishView(): void {
    if (this.closing) return;
    clearTimeout(this.viewTimer);
    this.viewTimer = undefined;
    this.canvasInbox.sync(this.hub.lesson?.lessonId ?? 'scratch');
    const view = this.view();
    if (view.lesson === null || view.lesson.ended) this.projection.stop();
    for (const window of this.options.windows.all())
      window.webContents.send(IPC_EVENTS.view, {
        ...view,
        window: this.options.windows.state(window.webContents.id),
      });
  }

  private pushStudentWork(ref: string, body: ViewFrameBody): void {
    const lesson = this.hub.lesson;
    const student = lesson?.students.get(ref);
    if (student === undefined) return;
    const strokes = this.strokes.get(ref) ?? new Map<string, { color: number; width: number; points: number[] }>();
    for (const op of body.ink ?? []) {
      if (op.op === 'clear') strokes.clear();
      else if (op.op === 'remove') for (const id of op.strokeIds) strokes.delete(id);
      else strokes.set(op.strokeId, { color: op.color, width: op.width, points: [...op.points] });
    }
    this.strokes.set(ref, strokes);
    const draft = body.draft;
    const frame: StudentWorkFrame = {
      ref,
      seat: student.seat,
      name: this.hub.classStore.nameOf(student.seat) ?? '',
      itemId: body.itemId ?? null,
      draft:
        draft === undefined
          ? null
          : draft.kind === 'choice'
            ? draft.option.toUpperCase()
            : draft.kind === 'multi_choice'
              ? draft.options.join('+').toUpperCase()
              : draft.kind === 'true_false'
                ? draft.value
                  ? '对'
                  : '错'
                : draft.kind === 'number' || draft.kind === 'expression'
                  ? draft.text
                  : null,
      strokes: [...strokes.entries()].map(([id, stroke]) => ({ id, ...stroke })),
      at: Date.now(),
    };
    for (const window of this.options.windows.all()) window.webContents.send(IPC_EVENTS.studentWork, frame);
  }

  async close(): Promise<void> {
    if (this.closing) return;
    this.closing = true;
    this.captureAbort?.abort();
    this.projection.stop();
    if (this.discoveryTimer !== undefined) clearInterval(this.discoveryTimer);
    if (this.viewTimer !== undefined) clearTimeout(this.viewTimer);
    await Promise.allSettled(this.commandsInFlight);
    await this.hub.close();
    await this.archive.close();
  }
}
