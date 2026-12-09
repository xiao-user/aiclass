import { app, clipboard, desktopCapturer, nativeImage, screen, shell, systemPreferences, type IpcMain } from 'electron';
import { capturePixels, type CaptureSelection } from '../../shared/capture';
import { join } from 'node:path';
import { captureFrameForPlatform, captureRegionForPlatform } from './region-capture-backend';
import { MacCaptureDaemon, requestRegionCaptureAccess } from './region-capture';
import { assertCapturePlatform } from '../../shared/capture-platform';
import { PreparedStore } from './prepared-store';
import type { ViewFrameBody } from '@aiclass/classroom-protocol';
import type { BoardView, StudentWorkFrame } from '../../shared/board-view';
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
import { ARCHIVE_IMAGE, ARCHIVE_LESSON_ID, ExerciseArchiveSync } from '../gateway/exercise-archive';
import { GatewaySettingsStore } from '../gateway/settings';
import { handleTrusted } from '../ipc';
import { CloudClassroomClient } from '../hub/cloud-client';
import { MAX_PROJECTION_BYTES } from '../hub/cloud-screen';
import { FileStore, imageDimensions, sniffImage } from '../hub/store/file-store';
import type { DynamicAppResource } from '../app-protocol';
import { EventLog } from '../hub/store/event-log';
import { planRosterAddition } from '../../shared/roster-input';
import { HubService, type OnlineJudge } from '../hub/service';
import { StudentWork } from '../hub/student-work';
import { toItemDraft } from '../hub/item-draft';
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
  readonly onlineJudge?: OnlineJudge;
  readonly cloud?: CloudClassroomClient;
  readonly port?: number;
  readonly host?: string;
  readonly addresses?: readonly string[];
}

export class BoardController {
  readonly files: FileStore;
  private readonly hub: HubService | undefined;
  private readonly options: ControllerOptions;
  private readonly timer: SystemTimer;
  private readonly prepared: PreparedStore | undefined;
  private readonly gatewayStore: GatewaySettingsStore;
  private readonly archive: ExerciseArchiveSync | undefined;
  private cloudTimer: NodeJS.Timeout | undefined;
  private cloudUnsubscribe: (() => void) | undefined;
  private readonly canvasInbox = new CanvasInbox();
  private readonly projection: ScreenProjection;
  private projectionError: string | null = null;
  private resumable: boolean;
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
  private readonly cloudFolderMeta = new Map<string, { readonly module?: PracticeModule; readonly subject?: string }>();
  private captureKind: import('@aiclass/classroom-protocol').ItemKind = 'choice';
  private captureOptionCount = 4;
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
  private readonly studentWork = new StudentWork();

  private constructor(
    hub: HubService | undefined,
    options: ControllerOptions,
    timer: SystemTimer,
    prepared: PreparedStore | undefined,
    gatewayStore: GatewaySettingsStore,
  ) {
    this.hub = hub;
    this.options = options;
    this.timer = timer;
    this.prepared = prepared;
    this.gatewayStore = gatewayStore;
    this.files = hub?.files ?? new FileStore(options.dataDir);
    if (process.platform === 'darwin') this.macCaptureDaemon = new MacCaptureDaemon(macCaptureHelper());
    if (hub)
      this.archive = new ExerciseArchiveSync(options.dataDir, options.box, this.files, () => gatewayStore.settings);
    this.resumable = hub !== undefined && EventLog.unfinished(options.dataDir).length > 0;
    this.projection = new ScreenProjection({
      lesson: () => {
        const lesson = options.cloud?.view().lesson ?? hub?.lesson;
        return lesson?.ended === false ? lesson.lessonId : undefined;
      },
      capture: (displayId) => this.captureScreen(displayId),
      publish: async (frame, lessonId, signal) =>
        result(
          options.cloud
            ? await options.cloud.publishScreen(frame, lessonId, signal)
            : hub!.setScene(frame.bytes, true, frame),
        ),
      failed: (message) => {
        if (hub?.lesson?.ended === false) hub.clearScene();
        void options.cloud?.stopScreen();
        this.projectionError = message;
        this.scheduleView();
        console.error('[screen projection]', message);
      },
    });
  }

  static async create(options: ControllerOptions): Promise<BoardController> {
    const holder: { controller?: BoardController } = {};
    const [timer, prepared, gatewayStore, hub] = await Promise.all([
      SystemTimer.open(options.dataDir, options.box),
      options.cloud ? Promise.resolve(undefined) : PreparedStore.open(options.dataDir, options.box),
      GatewaySettingsStore.open(options.dataDir, options.box, options.cloud !== undefined),
      options.cloud
        ? Promise.resolve(undefined)
        : HubService.start({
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
          }),
    ]);
    const controller = new BoardController(hub, options, timer, prepared, gatewayStore);
    holder.controller = controller;
    try {
      if (hub) await controller.enterDefaultLesson(hub);
    } catch (error) {
      await controller.close();
      throw error;
    }
    options.windows.onChange((immediate) => {
      if (controller.lastCapture && !options.windows.selectingScreen) controller.cancelCapture();
      if (immediate) controller.publishView();
      else controller.scheduleView();
    });
    if (process.platform === 'darwin' && systemPreferences.getMediaAccessStatus('screen') === 'granted')
      void controller.macCaptureDaemon?.warm();
    if (options.cloud) {
      const cloud = options.cloud;
      controller.cloudUnsubscribe = cloud.subscribe(() => {
        if (!controller.closing) void cloud.refresh().then(() => controller.publishView());
      });
      void controller.pollCloud(cloud);
    } else {
      controller.discoveryTimer = setInterval(() => void controller.refreshClass(), 15_000);
      controller.discoveryTimer.unref();
    }
    return holder.controller;
  }

  syncAfterWake(): void {
    if (this.closing) return;
    this.publishView();
    if (this.options.cloud) void this.options.cloud.refresh().then(() => this.publishView());
  }

  private async pollCloud(cloud: CloudClassroomClient): Promise<void> {
    await cloud.refresh();
    if (this.closing) return;
    this.publishView();
    const intervalMs = cloud.streaming ? 15_000 : 1_500;
    this.cloudTimer = setTimeout(() => void this.pollCloud(cloud), intervalMs);
    this.cloudTimer.unref();
  }

  view(senderId?: number): BoardView {
    const settings = this.gatewayStore.settings;
    const gateway = settings === undefined ? null : { url: settings.url };
    const cloud = this.options.cloud;
    const local = this.prepared;
    const captureFolder = this.options.windows.kindFor(senderId) === 'capture' && this.lastCapture?.folderId;
    const base = cloud?.view() ?? buildBoardView(this.hub!, Date.now(), this.resumable);
    const prepared = captureFolder
      ? (cloud?.preparedForCapture() ?? local?.folder(captureFolder))
      : (base.prepared ?? local?.state);
    const preparation = local
      ? local.index
      : base.preparation && this.cloudFolderMeta.size > 0
        ? {
            ...base.preparation,
            folders: base.preparation.folders.map((item) => {
              const meta = this.cloudFolderMeta.get(item.id);
              if (!meta) return item;
              return {
                ...item,
                ...(item.module === undefined && meta.module !== undefined ? { module: meta.module } : {}),
                ...(item.subject === undefined && meta.subject !== undefined ? { subject: meta.subject } : {}),
              };
            }),
          }
        : base.preparation;
    return {
      ...base,
      gateway,
      lastCapture: this.lastCapture,
      window: this.options.windows.state(senderId),
      projection: { displayId: this.projection.displayId ?? null, error: this.projectionError },
      timer: this.timer.state,
      ...(captureFolder ? { prepared: prepared ?? EMPTY_PREPARED } : prepared ? { prepared } : {}),
      ...(preparation ? { preparation } : {}),
      practiceLibraryRevision: this.practiceLibraryRevision,
      ...(this.practiceReviewTarget ? { practiceReviewTarget: this.practiceReviewTarget } : {}),
    };
  }

  async resolveResource(pathname: string): Promise<DynamicAppResource | undefined> {
    if (pathname.startsWith('/capture-frame/')) {
      const at = Number(pathname.slice('/capture-frame/'.length));
      if (!this.captureFrame || this.captureFrame.at !== at) return undefined;
      return { bytes: this.captureFrame.bytes, mime: this.captureFrame.mime, immutable: false };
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
      const file = (await this.files.getAsync(pathname)) ?? (await this.options.cloud?.figure(pathname));
      if (!file || file.bytes.length > 32 * 1024 * 1024) return undefined;
      return { bytes: file.bytes, mime: file.mime, immutable: true };
    }
    return undefined;
  }

  private hubChanged(): void {
    if (this.hub) this.archive?.observe(this.hub.lesson, this.hub.classStore.roster);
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
      const file =
        typeof url === 'string'
          ? ((await this.files.getAsync(url)) ?? (await this.options.cloud?.figure(url)))
          : undefined;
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
    handleTrusted(ipcMain, IPC.report, allowedOrigins, () =>
      this.hub ? buildReport(this.hub) : this.options.cloud!.report(),
    );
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
    const {
      hub,
      options: { cloud },
    } = this;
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
          if (cloud) {
            const applied = await this.runCloud(cloud, command);
            if (!applied.ok) return applied;
            if (command.c === 'prepared.create' && (command.module !== undefined || command.subject !== undefined)) {
              const createdId = cloud.view().preparation?.activeId;
              if (createdId) {
                this.cloudFolderMeta.set(createdId, {
                  ...(command.module === undefined ? {} : { module: command.module }),
                  ...(command.subject === undefined ? {} : { subject: command.subject }),
                });
              }
            }
            if (command.c === 'prepared.delete') this.cloudFolderMeta.delete(command.folderId);
          }
          const local = this.prepared;
          if (command.c === 'prepared.create')
            await local?.create(command.name, {
              ...(command.module === undefined ? {} : { module: command.module }),
              ...(command.subject === undefined ? {} : { subject: command.subject }),
            });
          if (command.c === 'prepared.select') {
            const capture = this.options.windows.kindFor(senderId) === 'capture' ? this.lastCapture : null;
            await local?.select(command.folderId);
            if (capture && this.lastCapture === capture) {
              this.lastCapture = {
                ...this.lastCapture,
                folderId: command.folderId,
              };
              cloud?.captureFolder(command.folderId);
            }
          }
          if (command.c === 'prepared.rename') await local?.rename(command.folderId, command.name);
          if (command.c === 'prepared.delete') {
            await local?.delete(command.folderId);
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
          (!fromCapture ||
            this.lastCapture?.at !== command.at ||
            this.lastCapture.purpose !== 'quick' ||
            (cloud && this.lastCapture.folderId !== command.folderId))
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
          if (!cloud) for (const url of input.figureUrls) figureUrls.add(url);
        }
        if (!cloud && figureUrls.size > 0) {
          const checks = await Promise.all([...figureUrls].map((url) => this.files.hasAsync(url)));
          if (checks.some((exists) => !exists)) return { ok: false, error: '备题图片已丢失，请重新截题' };
        }
        if (command.at !== undefined && this.lastCapture?.at !== command.at)
          return { ok: false, error: '备题窗口已更新，请重新打开' };
        try {
          if (cloud) {
            if (command.at !== undefined && !cloud.preparedForCapture())
              return { ok: false, error: '题组已更新，请重新选择' };
            const saved = await this.runCloud(cloud, command);
            if (!saved.ok) return saved;
          } else {
            await this.prepared!.save(command.value, command.folderId ?? this.lastCapture?.folderId, command.revision);
          }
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
        if (cloud) {
          const sent = await this.runCloud(cloud, command);
          if (sent.ok) {
            const cView = this.view(senderId);
            const active = cView.preparation?.folders.find(
              (f) => f.id === (command.folderId ?? cView.preparation?.activeId),
            );
            this.options.windows.open(folderModule(active));
          }
          return sent;
        }
        let prepared: ReturnType<PreparedStore['folder']>;
        try {
          prepared = this.prepared!.folder(command.folderId);
        } catch (error) {
          return { ok: false, error: error instanceof Error ? error.message : '备课文件夹无法读取' };
        }
        const drafts =
          command.problemIds === undefined
            ? prepared.drafts
            : prepared.drafts.filter((draft) => command.problemIds!.includes(draft.problemId));
        if (!drafts.length) return { ok: false, error: '请先添加题目' };
        if (hub && (!hub.lesson || hub.lesson.ended)) {
          if (!command.startLesson) return { ok: false, error: '当前不在课堂，请先上课再开始练习' };
          await this.enterDefaultLesson(hub);
        }
        const open: BoardCommand = {
          c: 'items.open',
          drafts,
          exerciseTitle: prepared.name,
          allowChange: prepared.allowChange,
          timerSeconds: prepared.timerSeconds,
        };
        const sent = await this.runLocalClassroom(hub!, open);
        if (sent.ok) this.options.windows.open(folderModule(prepared));
        return sent;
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
        this.options.windows.revealCapture();
        return { ok: true };
      case 'capture.finish':
        if (this.options.windows.kindFor(senderId) !== 'capture') return { ok: false, error: '请从截题窗口操作' };
        this.cancelCapture();
        return { ok: true };
      case 'join.copyLink': {
        const link = cloud?.view().lesson?.joinLink ?? hub?.joinLink();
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
        if (hub?.lesson?.ended === false) this.syncTimerToLesson(hub);
        if (cloud?.view().lesson?.ended === false) {
          const remaining = command.c === 'timer.pause' ? null : this.timer.remaining();
          const synced = await this.runCloud(cloud, {
            c: 'timer.set',
            seconds: remaining !== null && remaining > 0 ? Math.ceil(remaining / 1000) : null,
            label: this.timer.state.label,
          });
          if (!synced.ok) return synced;
        }
        this.publishView();
        return { ok: true };
      }
      case 'gateway.set': {
        const url = normalizeGatewayUrl(command.url);
        if (url === undefined) return { ok: false, error: '网关地址不对（要 http:// 或 https:// 开头）' };
        await this.gatewayStore.write({ url, token: command.token.trim() });
        this.archive?.sync();
        this.scheduleView();
        return { ok: true };
      }
      case 'app.quit':
        if (hub?.lesson?.ended === false) return { ok: false, error: '先下课再退出' };
        this.options.windows.prepareToQuit();
        setImmediate(() => app.quit());
        return { ok: true };
      case 'screen.start': {
        if (!['toolbar', 'toolbar-panel'].includes(this.options.windows.kindFor(senderId)))
          return { ok: false, error: '请从系统控制条启动投屏' };
        this.projectionError = null;
        const applied = await this.projection.start(this.options.windows.displayFor(senderId).id);
        if (cloud) await cloud.refresh();
        this.publishView();
        return applied;
      }
      case 'scene.clear': {
        this.projection.stop();
        this.projectionError = null;
        const applied = cloud ? await cloud.stopScreen(true) : hub!.clearScene();
        if (cloud) await cloud.refresh();
        this.publishView();
        return result(applied);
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
      default:
        return cloud ? this.runCloud(cloud, command) : this.runLocalClassroom(hub!, command);
    }
  }

  private async runCloud(cloud: CloudClassroomClient, command: BoardCommand): Promise<CommandResult> {
    switch (command.c) {
      case 'view.start':
        return result(await cloud.startWork(command.ref, (frame) => this.sendStudentWork(frame)));
      case 'view.stop':
        return cloud.stopWork();
      case 'lesson.start':
      case 'lesson.end':
        this.cancelCapture();
        break;
      case 'roster.set':
      case 'prepared.create':
      case 'prepared.select':
      case 'prepared.rename':
      case 'prepared.delete':
      case 'prepared.save':
      case 'prepared.publish':
      case 'join.confirm':
      case 'items.open':
      case 'items.close':
      case 'item.reveal':
      case 'item.correct':
      case 'item.void':
      case 'focus.set':
      case 'timer.set':
      case 'pick':
      case 'buzz.open':
      case 'buzz.cancel':
      case 'share.start':
      case 'share.stop':
      case 'practice.suggest':
        break;
      default:
        return { ok: false, error: '云课堂暂不支持此操作' };
    }
    const applied = await cloud.execute(command, this.files);
    this.publishView();
    return result(applied);
  }

  private async runLocalClassroom(hub: HubService, command: BoardCommand): Promise<CommandResult> {
    switch (command.c) {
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
          this.syncTimerToLesson(hub);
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
        this.syncTimerToLesson(hub);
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
      case 'items.open':
        return result(
          hub.openItems(command.drafts.map(toItemDraft), {
            ...(command.exerciseTitle === undefined ? {} : { exerciseTitle: command.exerciseTitle }),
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
      case 'pick':
        return result(hub.pickRandom(command.fromHands));
      case 'buzz.open':
        return result(hub.openBuzz(command.excludeWinners));
      case 'buzz.cancel':
        return result(hub.cancelBuzz());
      case 'view.start':
        return result(hub.startView(command.ref));
      case 'view.stop':
        return result(hub.stopView());
      case 'share.start':
        return result(hub.startShare(command.refs, command.anonymous));
      case 'share.stop':
        return result(hub.stopShare());
      case 'practice.suggest':
        return result(hub.suggestPractice(command.kp));
      default:
        return { ok: false, error: '课堂不支持此操作' };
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
    const width = this.options.cloud ? Math.min(1600, Math.max(1, Math.round(1600 * ratio))) : 1600;
    const sources = await desktopCapturer.getSources({
      types: ['screen'],
      thumbnailSize: { width, height: Math.max(1, Math.round(width / ratio)) },
    });
    const image = sources.find((source) => source.display_id === String(displayId))?.thumbnail;
    if (image === undefined || image.isEmpty()) throw new Error('无法读取当前屏幕，请检查屏幕录制权限');
    if (!this.options.cloud) return { bytes: image.toPNG(), ...image.getSize() };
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
    void captureFrameForPlatform({
      platform: process.platform,
      systemVersion: process.getSystemVersion(),
      display,
      signal: abort.signal,
      helper: macCaptureHelper(),
      ...(this.macCaptureDaemon ? { daemon: this.macCaptureDaemon } : {}),
      excludedPid: process.pid,
      windows: {
        excluded: () => this.options.windows.captureExcluded,
        sources: (options) => desktopCapturer.getSources(options),
      },
      parseDimensions: imageDimensions,
    }).then(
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
    this.options.cloud?.captureFolder(undefined);
    this.captureDisplayId = undefined;
    this.captureSelected?.(null);
    this.captureSelected = undefined;
    this.options.windows.finishCapture();
    this.publishView();
  }
  private async enterDefaultLesson(hub: HubService): Promise<void> {
    if (hub.lesson && !hub.lesson.ended) return;
    if (!hub.resumeUnfinished()) hub.startLesson();
    if (!this.timer.hasSaved && hub.lesson?.timer)
      await this.timer.adopt({ endsAt: hub.lesson.timer.endsAt, label: hub.lesson.timer.label ?? null });
    this.resumable = false;
    this.syncTimerToLesson(hub);
    this.canvasInbox.sync(hub.lesson!.lessonId);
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
    if (quick && this.prepared && captureModule && !context?.preferDaily) {
      const active = this.prepared.index.folders.find((f) => f.id === this.prepared!.index.activeId);
      if (folderModule(active) !== captureModule) {
        const existing = this.prepared.index.folders.find((item) => folderModule(item) === captureModule);
        if (existing) {
          await this.prepared.select(existing.id);
          this.publishView();
        }
      }
    }
    const folderId = context?.preferDaily ? undefined : this.view(senderId).preparation?.activeId;
    if (quick && !context?.preferDaily && folderId === undefined)
      return { ok: false, error: '等待云端题组加载后再截题' };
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
    this.options.cloud?.captureFolder(folderId);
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

  private async refreshClass(): Promise<void> {
    const hub = this.hub;
    if (!hub || this.closing || this.discoveryBusy) return;
    const roster = hub.classStore.roster;
    const lesson = hub.lesson;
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
        await hub.setRoster((current) => {
          if (
            current.school !== roster.school ||
            current.grade !== roster.grade ||
            current.className !== roster.className
          )
            return undefined;
          const members = new Map(current.students.map((student) => [student.seat, student]));
          for (const student of found.students) {
            const bound = hub.classStore.bindingBySeat(student.seat);
            if (bound === undefined || bound.installId === student.deviceId) members.set(student.seat, student);
          }
          return { ...current, students: [...members.values()].sort((a, b) => Number(a.seat) - Number(b.seat)) };
        });
      }
      const current = hub.classStore.roster;
      if (
        !this.closing &&
        lesson !== undefined &&
        hub.lesson === lesson &&
        current.school === roster.school &&
        current.grade === roster.grade &&
        current.className === roster.className
      ) {
        const link = hub.joinLink();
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

  private syncTimerToLesson(hub: HubService): void {
    const remaining = this.timer.remaining();
    hub.setTimer(remaining !== null && remaining > 0 ? remaining : null, this.timer.state.label ?? undefined);
  }

  private scheduleView(): void {
    if (this.closing || this.viewTimer !== undefined) return;
    this.viewTimer = setTimeout(() => this.publishView(), VIEW_PUSH_MS);
  }

  private lessonScope(): string {
    return this.hub?.lesson?.lessonId ?? this.options.cloud?.view().lesson?.lessonId ?? 'scratch';
  }

  private publishView(): void {
    if (this.closing) return;
    clearTimeout(this.viewTimer);
    this.viewTimer = undefined;
    this.canvasInbox.sync(this.lessonScope());
    const view = this.view();
    if (view.lesson === null || view.lesson.ended) {
      this.projection.stop();
      void this.options.cloud?.stopScreen();
    }
    for (const window of this.options.windows.activeWindows())
      window.webContents.send(IPC_EVENTS.view, {
        ...view,
        window: this.options.windows.state(window.webContents.id),
      });
  }

  private pushStudentWork(ref: string, body: ViewFrameBody): void {
    const hub = this.hub;
    const frame = hub && this.studentWork.update(hub, ref, body);
    if (frame) this.sendStudentWork(frame);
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
    if (this.discoveryTimer !== undefined) clearInterval(this.discoveryTimer);
    if (this.viewTimer !== undefined) clearTimeout(this.viewTimer);
    await Promise.allSettled(this.commandsInFlight);
    await this.files.flush();
    clearTimeout(this.cloudTimer);
    this.cloudUnsubscribe?.();
    await Promise.all([this.options.cloud?.stopWork(), this.options.cloud?.stopScreen()]);
    await this.hub?.close();
    await this.archive?.close();
  }
}
