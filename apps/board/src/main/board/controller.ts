import { execFile } from 'node:child_process';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { promisify } from 'node:util';
import { app, clipboard, desktopCapturer, nativeImage, screen, shell, systemPreferences, type IpcMain } from 'electron';
import { capturePixels, type CaptureSelection } from '../../shared/capture';
import { captureFrameForPlatform, captureRegionForPlatform } from './region-capture-backend';
import { MacCaptureDaemon, requestRegionCaptureAccess } from './region-capture';
import { assertCapturePlatform, supportsWindowsCaptureExclusion } from '../../shared/capture-platform';
import { PreparedStore } from './prepared-store';
import type { AppUpdateView, BoardView, StudentWorkFrame } from '../../shared/board-view';
import { EMPTY_PREPARED, folderModule, type PracticeModule } from '../../shared/prepared';
import { parseCanvasImage } from '../../shared/canvas-inbox';
import { CanvasInbox } from './canvas-inbox';
import { ScreenProjection } from './screen-projection';
import { SystemTimer } from './system-timer';
import { parseCommand, type BoardCommand, type CommandResult } from '../../shared/commands';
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
import { ARCHIVE_IMAGE, ARCHIVE_LESSON_ID } from '../gateway/exercise-archive';
import { GatewaySettingsStore } from '../gateway/settings';
import { handleTrusted } from '../ipc';
import { FileStore, imageDimensions, sniffImage } from '../hub/store/file-store';
import type { DynamicAppResource } from '../app-protocol';
import { toItemDraft } from '../hub/item-draft';
import { ProtocolValidator } from '../hub/protocol-validator';
import type { SecretBox } from '../hub/store/secure-file';
import { LocalPreviewBackend, type ClassroomBackend } from '../realtime/v2-adapter';
import type { BoardWindows } from './windows';

const VIEW_PUSH_MS = 100;
const MAX_PROJECTION_BYTES = 192 * 1024;

const execFileAsync = promisify(execFile);

function macCaptureHelper(): string {
  return app.isPackaged
    ? join(process.resourcesPath, 'native/screen-capture')
    : join(__dirname, '../native/screen-capture');
}

function winCaptureHelper(): string {
  return app.isPackaged
    ? join(process.resourcesPath, 'native/ScreenCapture.exe')
    : join(__dirname, '../native/ScreenCapture.exe');
}

async function runWinNativeFrame(
  rect: { readonly x: number; readonly y: number; readonly width: number; readonly height: number },
  signal?: AbortSignal,
): Promise<
  { readonly bytes: Buffer; readonly mime: string; readonly width: number; readonly height: number } | undefined
> {
  const helper = winCaptureHelper();
  if (!existsSync(helper)) return undefined;
  const { stdout } = await execFileAsync(
    helper,
    ['frame', String(rect.x), String(rect.y), String(rect.width), String(rect.height)],
    { encoding: 'buffer', maxBuffer: 64 * 1024 * 1024, windowsHide: true, ...(signal ? { signal } : {}) },
  );
  if (!Buffer.isBuffer(stdout) || stdout.length < 16) return undefined;
  const dims = imageDimensions(stdout) ?? { width: rect.width, height: rect.height };
  return { bytes: stdout, mime: 'image/jpeg', width: dims.width, height: dims.height };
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
  figure_unavailable: '云端题图不可用，请重新添加图片',
  student_not_joined: '这个学生不在课上',
  pending_not_found: '这个请求已经失效',
  projection_ended: '投屏已停止，请重新开始',
  projection_running: '已有大屏正在投屏',
  storage_unavailable: '暂时无法保存设备绑定，请重试',
};

function result(value: CommandResult): CommandResult {
  return value.ok ? { ok: true } : { ok: false, error: ERROR_TEXT[value.error] ?? value.error };
}

export interface ControllerOptions {
  readonly dataDir: string;
  readonly box: SecretBox;
  readonly windows: BoardWindows;
  readonly selfCheck: boolean;
  readonly classroom?: ClassroomBackend;
  readonly appVersion?: string;
  readonly getUpdateState?: () => AppUpdateView;
  readonly onCheckUpdate?: () => Promise<CommandResult>;
  readonly onInstallUpdate?: () => CommandResult;
  readonly onOpenLogs?: () => Promise<CommandResult>;
  readonly onSwitchAccount?: () => Promise<CommandResult>;
}

export class BoardController {
  readonly files: FileStore;
  private readonly classroom: ClassroomBackend;
  private readonly options: ControllerOptions;
  private readonly timer: SystemTimer;
  private readonly prepared: PreparedStore;
  private readonly gatewayStore: GatewaySettingsStore;
  private classroomUnsubscribe: (() => void) | undefined;
  private readonly canvasInbox = new CanvasInbox();
  private readonly projection: ScreenProjection;
  private projectionError: string | null = null;
  private lastCapture: BoardView['lastCapture'] = null;
  private captureFrame: {
    readonly at: number;
    readonly bytes: Buffer;
    readonly mime: string;
    readonly width: number;
    readonly height: number;
  } | null = null;
  private readonly macCaptureDaemon: MacCaptureDaemon | undefined;
  private practiceLibraryRevision = 0;
  private practiceReviewTarget?: PracticeModule;
  private captureKind: import('@aiclass/classroom-protocol').ItemKind = 'choice';
  private captureOptionCount = 4;
  private capturing = false;
  private requestingCaptureAccess = false;
  private captureDisplayId: number | undefined;
  private captureAbort: AbortController | undefined;
  private readonly preparedValidator = new ProtocolValidator();
  private captureSelected: ((result: CaptureResult | null) => void) | undefined;
  private viewTimer: NodeJS.Timeout | undefined;
  private closing = false;
  private readonly commandsInFlight = new Set<Promise<CommandResult>>();

  private constructor(
    classroom: ClassroomBackend,
    options: ControllerOptions,
    timer: SystemTimer,
    prepared: PreparedStore,
    gatewayStore: GatewaySettingsStore,
  ) {
    this.classroom = classroom;
    this.options = options;
    this.timer = timer;
    this.prepared = prepared;
    this.gatewayStore = gatewayStore;
    this.files = new FileStore(options.dataDir);
    if (process.platform === 'darwin') this.macCaptureDaemon = new MacCaptureDaemon(macCaptureHelper());
    this.projection = new ScreenProjection({
      lesson: () => {
        const lesson = this.classroom.view().lesson;
        return lesson?.ended === false ? lesson.lessonId : undefined;
      },
      capture: (displayId) => this.captureScreen(displayId),
      publish: async (frame) => result(await this.classroom.publishScreen(frame)),
      failed: (message) => {
        this.classroom.stopScreen();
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
      GatewaySettingsStore.open(options.dataDir, options.box, options.classroom !== undefined),
    ]);
    const classroom = options.classroom ?? new LocalPreviewBackend();
    if (!options.classroom) {
      await classroom.execute({ c: 'lesson.start', title: '课堂' }, new FileStore(options.dataDir));
    }
    const controller = new BoardController(classroom, options, timer, prepared, gatewayStore);
    options.windows.onChange((immediate) => {
      if (controller.lastCapture && !options.windows.selectingScreen) controller.cancelCapture();
      if (immediate) controller.publishView();
      else controller.scheduleView();
    });
    if (process.platform === 'darwin' && systemPreferences.getMediaAccessStatus('screen') === 'granted')
      void controller.macCaptureDaemon?.warm();
    controller.classroomUnsubscribe = classroom.subscribe(() => {
      if (!controller.closing) controller.publishView();
    });
    void classroom.refresh().then(() => {
      if (!controller.closing) controller.publishView();
    });
    return controller;
  }

  syncAfterWake(): void {
    if (this.closing) return;
    this.publishView();
    void this.classroom.refresh().then(() => this.publishView());
  }

  notifyViewChanged(): void {
    if (!this.closing) this.publishView();
  }

  isLessonLive(): boolean {
    const lesson = this.classroom.view().lesson;
    return lesson !== null && !lesson.ended;
  }

  view(senderId?: number): BoardView {
    const settings = this.gatewayStore.settings;
    const gateway = settings === undefined ? null : { url: settings.url };
    const captureFolder = this.options.windows.kindFor(senderId) === 'capture' && this.lastCapture?.folderId;
    const base = this.classroom.view();
    const prepared = captureFolder ? this.prepared.folder(captureFolder) : this.prepared.state;
    const update = this.options.getUpdateState?.();
    return {
      ...base,
      ...(this.options.appVersion ? { appVersion: this.options.appVersion } : {}),
      ...(update ? { update } : {}),
      gateway,
      lastCapture: this.lastCapture,
      window: this.options.windows.state(senderId),
      projection: { displayId: this.projection.displayId ?? null, error: this.projectionError },
      timer: this.timer.state,
      ...(captureFolder ? { prepared: prepared ?? EMPTY_PREPARED } : { prepared }),
      preparation: this.prepared.index,
      practiceLibraryRevision: this.practiceLibraryRevision,
      ...(this.practiceReviewTarget ? { practiceReviewTarget: this.practiceReviewTarget } : {}),
    };
  }

  async resolveResource(pathname: string): Promise<DynamicAppResource | undefined> {
    if (pathname.startsWith('/capture-frame/')) {
      const at = Number(pathname.slice('/capture-frame/'.length));
      if (!Number.isSafeInteger(at) || this.captureFrame?.at !== at) return undefined;
      return { bytes: this.captureFrame.bytes, mime: this.captureFrame.mime, immutable: true };
    }
    if (pathname.startsWith('/archive/')) {
      const name = ARCHIVE_IMAGE.exec(pathname.slice('/archive'.length))?.[1];
      if (!name) return undefined;
      try {
        const response = await this.gatewayClient().archiveFigure(name);
        const mime = response.headers.get('Content-Type');
        if (!mime || !/^image\/(png|jpeg|webp)$/.test(mime)) return undefined;
        const bytes = Buffer.from(await response.arrayBuffer());
        if (bytes.length > 32 * 1024 * 1024) return undefined;
        return { bytes, mime, immutable: true };
      } catch {
        return undefined;
      }
    }
    if (pathname.startsWith('/files/')) {
      const file = await this.files.getAsync(pathname);
      if (!file || file.bytes.length > 32 * 1024 * 1024) return undefined;
      return { bytes: file.bytes, mime: file.mime, immutable: true };
    }
    return undefined;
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
    handleTrusted(ipcMain, IPC.capture, allowedOrigins, ([quick, batch, rawContext], event) => {
      const ctx =
        rawContext && typeof rawContext === 'object'
          ? {
              ...(typeof (rawContext as Record<string, unknown>)['subject'] === 'string'
                ? { subject: ((rawContext as Record<string, unknown>)['subject'] as string).trim().slice(0, 32) }
                : {}),
              ...((rawContext as Record<string, unknown>)['preferDaily'] === true ? { preferDaily: true } : {}),
            }
          : undefined;
      return this.capture(event.sender.id, quick !== false, batch === true, ctx);
    });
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
      if (typeof url === 'string' && (url.startsWith('https://') || url.startsWith('http://'))) {
        const res = await fetch(url, { signal: AbortSignal.timeout(15_000) });
        const mime = res.headers.get('Content-Type') ?? 'image/png';
        const bytes = Buffer.from(await res.arrayBuffer());
        if (!res.ok || bytes.length > 32 * 1024 * 1024) throw new Error('图片无法读取');
        return `data:${mime};base64,${bytes.toString('base64')}`;
      }
      const file = typeof url === 'string' ? await this.files.getAsync(url) : undefined;
      if (!file || file.bytes.length > 32 * 1024 * 1024) throw new Error('图片无法读取');
      return `data:${file.mime};base64,${file.bytes.toString('base64')}`;
    });
    handleTrusted(ipcMain, IPC.captureCommit, allowedOrigins, ([source, rawBytes], event) => {
      if (
        this.options.windows.kindFor(event.sender.id) !== 'capture' ||
        typeof source !== 'object' ||
        source === null ||
        !this.lastCapture ||
        (source as { at?: unknown }).at !== this.lastCapture.at
      )
        throw new Error('选区已失效，请重新截题');
      if (!(rawBytes instanceof Uint8Array) || rawBytes.byteLength === 0 || rawBytes.byteLength > 32 * 1024 * 1024)
        throw new Error('截屏结果无法读取，请重新框选');
      const ext = sniffImage(rawBytes);
      if (!ext) throw new Error('截屏结果无法读取，请重新框选');
      const dims =
        imageDimensions(rawBytes) ??
        (() => {
          const image = nativeImage.createFromBuffer(Buffer.from(rawBytes));
          return image.isEmpty() ? undefined : image.getSize();
        })();
      if (!dims || dims.width < 8 || dims.height < 8) throw new Error('截屏结果无法读取，请重新框选');
      const { url } = this.files.putFast(rawBytes, ext);
      const saved: CaptureResult = { url, width: dims.width, height: dims.height };
      if (this.lastCapture.purpose === 'image') {
        this.captureSelected?.(saved);
        this.captureSelected = undefined;
      }
      return saved;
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
      if (this.capturing) throw new Error('正在截取选区');
      const session = this.lastCapture;
      const displayId = this.captureDisplayId;
      const display = screen.getAllDisplays().find((item) => item.id === displayId);
      if (
        !display ||
        !capturePixels(selection, display.size.width * display.scaleFactor, display.size.height * display.scaleFactor)
      )
        throw new Error('选区太小或超出屏幕，请重新框选');
      if (this.captureFrame?.at === session.at) {
        const pixels = capturePixels(selection, this.captureFrame.width, this.captureFrame.height);
        if (!pixels) throw new Error('选区太小或超出屏幕，请重新框选');
        const cropped = nativeImage.createFromBuffer(this.captureFrame.bytes).crop(pixels);
        if (cropped.isEmpty()) throw new Error('截屏结果无法读取，请重新框选');
        const bytes = cropped.toPNG();
        const { url } = this.files.putFast(bytes, 'png');
        const saved: CaptureResult = { url, ...cropped.getSize() };
        if (session.purpose === 'image') {
          this.captureSelected?.(saved);
          this.captureSelected = undefined;
        }
        return saved;
      }
      this.capturing = true;
      const abort = new AbortController();
      this.captureAbort = abort;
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
        if (this.lastCapture !== session) throw new Error('选区已失效，请重新截题');
        const dims =
          imageDimensions(bytes) ??
          (() => {
            const image = nativeImage.createFromBuffer(bytes);
            return image.isEmpty() ? undefined : image.getSize();
          })();
        if (!dims || dims.width < 8 || dims.height < 8) throw new Error('截屏结果无法读取，请重新框选');
        const { url } = this.files.putFast(bytes, 'png');
        if (this.lastCapture !== session) throw new Error('选区已失效，请重新截题');
        const saved: CaptureResult = { url, width: dims.width, height: dims.height };
        this.captureSelected?.(saved);
        this.captureSelected = undefined;
        return saved;
      } finally {
        if (this.captureAbort === abort) {
          this.captureAbort = undefined;
          this.capturing = false;
        }
      }
    });
    handleTrusted(ipcMain, IPC.report, allowedOrigins, () => this.classroom.report());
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
      this.canvasInbox.sync(this.lessonScope());
      const image = parseCanvasImage(value);
      if (typeof scope !== 'string' || image === undefined || !this.canvasInbox.send(scope, image))
        return { ok: false, error: '画布投递失败：课堂已切换或待处理内容过多' };
      this.options.windows.open('canvas');
      for (const window of this.options.windows.all()) window.webContents.send(IPC_EVENTS.canvasInbox, scope);
      return { ok: true };
    });
    handleTrusted(ipcMain, IPC.canvasInbox, allowedOrigins, ([scope], event) => {
      this.canvasInbox.sync(this.lessonScope());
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
    switch (command.c) {
      case 'prepared.review': {
        const view = this.view(senderId);
        const active = view.preparation?.folders.find((f) => f.id === view.preparation?.activeId);
        const target = folderModule(active);
        this.practiceReviewTarget = target;
        this.practiceLibraryRevision++;
        this.cancelCapture();
        this.options.windows.open(target);
        return { ok: true };
      }
      case 'prepared.create':
      case 'prepared.select':
      case 'prepared.rename':
      case 'prepared.delete': {
        try {
          if (command.c === 'prepared.create')
            await this.prepared.create(command.name, {
              ...(command.module === undefined ? {} : { module: command.module }),
              ...(command.subject === undefined ? {} : { subject: command.subject }),
            });
          if (command.c === 'prepared.select') {
            const capture = this.options.windows.kindFor(senderId) === 'capture' ? this.lastCapture : null;
            await this.prepared.select(command.folderId);
            if (capture && this.lastCapture === capture) {
              this.lastCapture = { ...this.lastCapture, folderId: command.folderId };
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
        const fromCapture = this.options.windows.kindFor(senderId) === 'capture';
        if (
          command.at !== undefined &&
          (!fromCapture || this.lastCapture?.at !== command.at || this.lastCapture.purpose !== 'quick')
        )
          return { ok: false, error: '备题窗口已更新，请重新打开' };
        const figureUrls = new Set<string>();
        for (const input of command.value.drafts) {
          const draft = toItemDraft(input);
          if (
            this.preparedValidator.checkDefinition('ItemPublic', { ...draft.item, itemId: 'itm_prepared' }) !==
              undefined ||
            this.preparedValidator.checkDefinition('AnswerKey', input.key) !== undefined
          )
            return { ok: false, error: '题目或答案格式有误' };
          for (const url of input.figureUrls) {
            if (!url.startsWith('http://') && !url.startsWith('https://')) figureUrls.add(url);
          }
        }
        if (figureUrls.size > 0) {
          const checks = await Promise.all([...figureUrls].map((url) => this.files.hasAsync(url)));
          if (checks.some((exists) => !exists)) return { ok: false, error: '备题图片已丢失，请重新截题' };
        }
        if (command.at !== undefined && this.lastCapture?.at !== command.at)
          return { ok: false, error: '备题窗口已更新，请重新打开' };
        try {
          await this.prepared.save(command.value, command.folderId ?? this.lastCapture?.folderId, command.revision);
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '备课未能保存，请重试' };
        }
        if (fromCapture) {
          const last = command.value.drafts.at(-1);
          if (last) {
            this.captureKind = last.kind;
            if (last.options.length >= 2) this.captureOptionCount = last.options.length;
            if (this.lastCapture)
              this.lastCapture = {
                ...this.lastCapture,
                defaultKind: this.captureKind,
                defaultOptionCount: this.captureOptionCount,
              };
          }
        }
        this.publishView();
        return { ok: true };
      }
      case 'prepared.publish': {
        let folder: ReturnType<PreparedStore['folder']>;
        try {
          folder = this.prepared.folder(command.folderId);
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '备课文件夹无法读取' };
        }
        const drafts =
          command.problemIds === undefined
            ? folder.drafts
            : folder.drafts.filter((draft) => command.problemIds!.includes(draft.problemId));
        if (!drafts.length) return { ok: false, error: '请先添加题目' };
        const liveLesson = this.classroom.view().lesson;
        if (!liveLesson || liveLesson.ended) {
          if (!command.startLesson) return { ok: false, error: '当前不在课堂，请先上课再开始练习' };
          const started = await this.classroom.execute({ c: 'lesson.start', title: folder.name }, this.files);
          if (!started.ok) return result(started);
        }
        const sent = await this.classroom.execute(
          {
            c: 'items.open',
            drafts,
            exerciseTitle: folder.name,
            allowChange: folder.allowChange,
            timerSeconds: folder.timerSeconds,
          },
          this.files,
        );
        if (sent.ok) this.options.windows.open(folderModule(folder));
        this.publishView();
        return result(sent);
      }
      case 'capture.pause': {
        if (this.options.windows.kindFor(senderId) !== 'capture' || this.lastCapture?.at !== command.at)
          return { ok: false, error: '截图已更新' };
        this.captureAbort?.abort();
        this.captureAbort = undefined;
        this.lastCapture = { ...this.lastCapture, paused: true };
        this.options.windows.pauseCapture();
        this.publishView();
        return { ok: true };
      }
      case 'capture.resume': {
        if (this.options.windows.kindFor(senderId) !== 'capture' || this.lastCapture?.at !== command.at)
          return { ok: false, error: '截图已更新' };
        const display =
          screen.getAllDisplays().find((item) => item.id === this.captureDisplayId) ??
          this.options.windows.displayFor(senderId);
        this.captureDisplayId = display.id;
        const nextAt = Math.max(Date.now(), this.lastCapture.at + 1);
        this.captureFrame = null;
        this.lastCapture = { ...this.lastCapture, at: nextAt, paused: false, frame: null, frameError: null };
        this.options.windows.resumeCapture(display.id);
        this.publishView();
        this.startFrameCapture(display, nextAt);
        return { ok: true };
      }
      case 'capture.ready':
        if (this.options.windows.kindFor(senderId) !== 'capture' || this.lastCapture?.at !== command.at)
          return { ok: false, error: '截图已更新' };
        if (process.platform === 'win32' && !supportsWindowsCaptureExclusion(process.getSystemVersion())) {
          if (this.lastCapture.frame || this.lastCapture.frameError) this.options.windows.revealCapture();
          return { ok: true };
        }
        this.options.windows.revealCapture();
        return { ok: true };
      case 'capture.finish':
        if (this.options.windows.kindFor(senderId) !== 'capture') return { ok: false, error: '请从截题窗口操作' };
        this.cancelCapture();
        return { ok: true };
      case 'join.copyLink': {
        const link = this.classroom.view().lesson?.joinLink;
        if (!link) return { ok: false, error: '还没上课' };
        await clipboard.writeText(link);
        return { ok: true };
      }
      case 'timer.set':
      case 'timer.pause':
      case 'timer.resume': {
        if (command.c === 'timer.set') await this.timer.set(command.seconds, command.label);
        else if (command.c === 'timer.pause') await this.timer.pause();
        else await this.timer.resume();
        if (this.classroom.view().lesson?.ended === false) {
          const remaining = command.c === 'timer.pause' ? null : this.timer.remaining();
          const synced = await this.classroom.execute(
            {
              c: 'timer.set',
              seconds: remaining !== null && remaining > 0 ? Math.ceil(remaining / 1000) : null,
              label: this.timer.state.label,
            },
            this.files,
          );
          if (!synced.ok) return result(synced);
        }
        this.publishView();
        return { ok: true };
      }
      case 'gateway.set': {
        const url = normalizeGatewayUrl(command.url);
        if (url === undefined) return { ok: false, error: '网关地址不对（要 http:// 或 https:// 开头）' };
        await this.gatewayStore.write({ url, token: command.token.trim() });
        this.scheduleView();
        return { ok: true };
      }
      case 'app.quit':
        this.options.windows.prepareToQuit();
        setImmediate(() => app.quit());
        return { ok: true };
      case 'screen.start': {
        if (!['toolbar', 'toolbar-panel'].includes(this.options.windows.kindFor(senderId)))
          return { ok: false, error: '请从系统控制条启动投屏' };
        this.projectionError = null;
        const applied = await this.projection.start(this.options.windows.displayFor(senderId).id);
        this.publishView();
        return applied;
      }
      case 'scene.clear': {
        this.projection.stop();
        this.projectionError = null;
        this.classroom.stopScreen();
        this.publishView();
        return { ok: true };
      }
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
      case 'app.update.check':
        return this.options.onCheckUpdate
          ? this.options.onCheckUpdate()
          : { ok: false, error: '当前运行环境暂不支持自动检查更新' };
      case 'app.update.install':
        if (this.isLessonLive()) return { ok: false, error: '正在上课中，下课退出后将自动完成更新' };
        return this.options.onInstallUpdate
          ? this.options.onInstallUpdate()
          : { ok: false, error: '当前没有可安装的新版本' };
      case 'app.logs.open':
        return this.options.onOpenLogs ? this.options.onOpenLogs() : { ok: false, error: '无法打开日志目录' };
      case 'app.account.switch':
        if (this.isLessonLive()) return { ok: false, error: '请先下课后再切换账号' };
        return this.options.onSwitchAccount
          ? this.options.onSwitchAccount()
          : { ok: false, error: '当前模式不支持切换账号' };
      case 'view.start':
        return result(await this.classroom.startWork(command.ref, (frame) => this.sendStudentWork(frame)));
      case 'view.stop':
        return result(await this.classroom.stopWork());
      case 'lesson.start':
      case 'lesson.end':
        this.cancelCapture();
        return result(await this.classroom.execute(command, this.files));
      default: {
        const applied = await this.classroom.execute(command, this.files);
        this.publishView();
        return result(applied);
      }
    }
  }

  private async bank(value: unknown): Promise<BankAnswer> {
    const query = parseBankQuery(value);
    if (query === undefined) return { ok: false, error: '查询格式不对' };
    try {
      const client = this.gatewayClient();
      switch (query.q) {
        case 'classes':
          return { ok: true, q: 'classes', classes: [] };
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
            this.files.put(bytes, extension),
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
    const ratio = display.size.width / display.size.height;
    const width = Math.min(1600, Math.max(1, Math.round(1600 * ratio)));
    const sources = await desktopCapturer.getSources({
      types: ['screen'],
      thumbnailSize: { width, height: Math.max(1, Math.round(width / ratio)) },
    });
    const matched =
      sources.find((source) => source.display_id === String(displayId)) ??
      (sources.length === 1 && sources[0]?.display_id === '' ? sources[0] : undefined);
    const image = matched?.thumbnail;
    if (image === undefined || image.isEmpty()) throw new Error('无法读取当前屏幕，请检查屏幕录制权限');
    const jpeg = image.toJPEG(80);
    if (jpeg.length <= MAX_PROJECTION_BYTES) return { bytes: jpeg, ...image.getSize() };
    const size = image.getSize();
    for (const scale of [0.8, 0.6, 0.45]) {
      const resized = image.resize({ width: Math.max(1, Math.floor(size.width * scale)), quality: 'best' });
      const bytes = resized.toJPEG(76);
      if (bytes.length <= MAX_PROJECTION_BYTES) return { bytes, ...resized.getSize() };
    }
    throw new Error('投屏画面过大，请切换到需要展示的页面');
  }

  private startFrameCapture(display: Electron.Display, sessionAt: number): void {
    this.captureAbort?.abort();
    const abort = new AbortController();
    this.captureAbort = abort;
    const winLegacy = process.platform === 'win32' && !supportsWindowsCaptureExclusion(process.getSystemVersion());
    const runCapture = async () => {
      if (winLegacy) {
        await new Promise((resolve) => setTimeout(resolve, 90));
        abort.signal.throwIfAborted();
      }
      const physicalBounds =
        process.platform === 'win32' && typeof screen.dipToScreenRect === 'function'
          ? screen.dipToScreenRect(null, display.bounds)
          : undefined;
      return captureFrameForPlatform({
        platform: process.platform,
        systemVersion: process.getSystemVersion(),
        display: physicalBounds ? { ...display, physicalBounds } : display,
        signal: abort.signal,
        helper: macCaptureHelper(),
        ...(this.macCaptureDaemon ? { daemon: this.macCaptureDaemon } : {}),
        excludedPid: process.pid,
        windows: {
          excluded: () => this.options.windows.captureExcluded,
          ...(process.platform === 'win32' ? { nativeFrame: runWinNativeFrame } : {}),
          sources: (options) => desktopCapturer.getSources(options),
        },
        parseDimensions: imageDimensions,
      });
    };
    void runCapture().then(
      (frame) => {
        if (this.captureAbort === abort) this.captureAbort = undefined;
        if (this.lastCapture?.at !== sessionAt || this.lastCapture.paused) return;
        this.captureFrame = { at: sessionAt, ...frame };
        this.lastCapture = {
          ...this.lastCapture,
          frame: { url: `/capture-frame/${sessionAt}`, width: frame.width, height: frame.height },
          frameError: null,
        };
        this.publishView();
        if (winLegacy) this.options.windows.revealCapture();
      },
      (error: unknown) => {
        if (this.captureAbort === abort) this.captureAbort = undefined;
        if (abort.signal.aborted || this.lastCapture?.at !== sessionAt || this.lastCapture.paused) return;
        this.lastCapture = {
          ...this.lastCapture,
          frame: null,
          frameError: error instanceof Error ? error.message : '无法读取屏幕画面，请重试',
        };
        this.publishView();
        if (winLegacy) this.options.windows.revealCapture();
      },
    );
  }

  private cancelCapture(): void {
    const abort = this.captureAbort;
    this.captureAbort = undefined;
    this.capturing = false;
    abort?.abort();
    this.lastCapture = null;
    this.captureFrame = null;
    this.captureDisplayId = undefined;
    this.captureSelected?.(null);
    this.captureSelected = undefined;
    this.options.windows.finishCapture();
    this.publishView();
  }

  private async capture(
    senderId: number,
    quick: boolean,
    batch: boolean,
    context?: { readonly subject?: string; readonly preferDaily?: boolean },
  ): Promise<CaptureAnswer> {
    if (this.capturing || this.requestingCaptureAccess || this.closing) return { ok: true, image: null };
    const senderKind = this.options.windows.kindFor(senderId);
    const captureModule: PracticeModule | undefined =
      senderKind === 'quiz' || senderKind === 'interactive' ? senderKind : undefined;
    if (quick && captureModule && !context?.preferDaily) {
      const active = this.prepared.index.folders.find((f) => f.id === this.prepared.index.activeId);
      if (folderModule(active) !== captureModule) {
        const existing = this.prepared.index.folders.find((item) => folderModule(item) === captureModule);
        if (existing) {
          await this.prepared.select(existing.id);
          this.publishView();
        }
      }
    }
    const folderId = context?.preferDaily ? undefined : this.view(senderId).preparation?.activeId;
    if (quick && !context?.preferDaily && folderId === undefined) return { ok: false, error: '等待题组加载后再截题' };
    try {
      assertCapturePlatform(process.platform, process.getSystemVersion());
      if (process.platform === 'darwin' && systemPreferences.getMediaAccessStatus('screen') !== 'granted') {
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
    const sessionAt = Math.max(Date.now(), (this.lastCapture?.at ?? 0) + 1);
    this.captureDisplayId = display.id;
    this.captureFrame = null;
    this.lastCapture = {
      at: sessionAt,
      purpose: quick ? 'quick' : 'image',
      ...(quick && batch ? { batch: true } : {}),
      review: false,
      ...(folderId === undefined ? {} : { folderId }),
      ...(captureModule ? { module: captureModule } : {}),
      ...(context?.subject ? { subject: context.subject } : {}),
      ...(context?.preferDaily ? { preferDaily: true } : {}),
      paused: false,
      frame: null,
      frameError: null,
      defaultKind: this.captureKind,
      defaultOptionCount: this.captureOptionCount,
    };
    try {
      if (process.platform === 'darwin') {
        this.startFrameCapture(display, sessionAt);
        this.options.windows.beginCapture(display.id);
        this.publishView();
      } else {
        this.options.windows.beginCapture(display.id);
        this.publishView();
        this.startFrameCapture(display, sessionAt);
      }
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

  private scheduleView(): void {
    if (this.closing || this.viewTimer !== undefined) return;
    this.viewTimer = setTimeout(() => this.publishView(), VIEW_PUSH_MS);
  }

  private lessonScope(): string {
    return this.classroom.view().lesson?.lessonId ?? 'scratch';
  }

  private publishView(): void {
    if (this.closing) return;
    clearTimeout(this.viewTimer);
    this.viewTimer = undefined;
    this.canvasInbox.sync(this.lessonScope());
    const view = this.view();
    if (view.lesson === null || view.lesson.ended) {
      this.projection.stop();
      this.classroom.stopScreen();
    }
    for (const window of this.options.windows.activeWindows())
      window.webContents.send(IPC_EVENTS.view, {
        ...view,
        window: this.options.windows.state(window.webContents.id),
      });
  }

  private sendStudentWork(frame: StudentWorkFrame | null): void {
    if (this.closing) return;
    for (const window of this.options.windows.all()) window.webContents.send(IPC_EVENTS.studentWork, frame);
  }

  async close(): Promise<void> {
    if (this.closing) return;
    this.closing = true;
    this.captureAbort?.abort();
    this.macCaptureDaemon?.dispose();
    this.projection.stop();
    if (this.viewTimer !== undefined) clearTimeout(this.viewTimer);
    await Promise.allSettled(this.commandsInFlight);
    await this.files.flush();
    this.classroomUnsubscribe?.();
    await this.classroom.stopWork();
    this.classroom.stopScreen();
    this.classroom.close();
  }
}
