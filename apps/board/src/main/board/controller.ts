// 大屏端主进程的控制层：界面的命令 → 中枢；中枢的变化 → 推给界面。
// 只做翻译和校验，课堂规则都在中枢的状态机里。
import { clipboard, desktopCapturer, screen, type IpcMain } from 'electron';
import type { ItemPublic, ViewFrameBody } from '@aiclass/classroom-protocol';
import type { BoardView, StudentWorkFrame } from '../../shared/board-view';
import { parseCommand, type BoardCommand, type CommandResult, type ItemDraftInput } from '../../shared/commands';
import { IPC, IPC_EVENTS, parseBankQuery, type BankAnswer, type CaptureResult } from '../../shared/ipc-contract';
import { prepareBankItems } from '../gateway/bank';
import { GatewayClient, GatewayError, normalizeGatewayUrl, type GatewaySettings } from '../gateway/client';
import { GatewaySettingsStore } from '../gateway/settings';
import { handleTrusted } from '../ipc';
import { EventLog } from '../hub/store/event-log';
import { parseRosterText } from '../hub/store/roster';
import { HubService, type HubResult, type ItemDraft, type OnlineJudge } from '../hub/service';
import { ProtocolValidator } from '../hub/protocol-validator';
import type { SecretBox } from '../hub/store/secure-file';
import { buildBoardView, buildReport } from '../hub/view-model';
import type { BoardWindows } from './windows';

const VIEW_PUSH_MS = 100;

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
};

function result(value: HubResult): CommandResult {
  return value.ok ? { ok: true } : { ok: false, error: ERROR_TEXT[value.error] ?? value.error };
}

export function toItemDraft(input: ItemDraftInput): ItemDraft {
  const item: Omit<ItemPublic, 'itemId'> = {
    kind: input.kind,
    source: input.source,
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
  private resumable: boolean;
  private lastCapture: BoardView['lastCapture'] = null;
  private viewTimer: NodeJS.Timeout | undefined;
  private readonly gatewayStore: GatewaySettingsStore;
  private gatewaySettings: GatewaySettings | undefined;
  private readonly strokes = new Map<string, Map<string, { color: number; width: number; points: number[] }>>();

  private constructor(hub: HubService, options: ControllerOptions) {
    this.hub = hub;
    this.options = options;
    this.resumable = EventLog.unfinished(options.dataDir).length > 0;
    this.gatewayStore = new GatewaySettingsStore(options.dataDir, options.box);
    this.gatewaySettings = this.gatewayStore.read();
  }

  static async create(options: ControllerOptions): Promise<BoardController> {
    // 中枢的回调要找到控制器，而控制器要等中枢起来才能建：用一个盒子接一下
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
      onChange: () => holder.controller?.scheduleView(),
      onViewFrame: (ref, body) => holder.controller?.pushStudentWork(ref, body),
    });
    holder.controller = new BoardController(hub, options);
    return holder.controller;
  }

  view(): BoardView {
    const gateway = this.gatewaySettings === undefined ? null : { url: this.gatewaySettings.url };
    return buildBoardView(this.hub, Date.now(), this.resumable, this.lastCapture, gateway);
  }

  register(ipcMain: Pick<IpcMain, 'handle'>, allowedOrigins: readonly string[]): void {
    handleTrusted(ipcMain, IPC.getView, allowedOrigins, () => this.view());
    handleTrusted(ipcMain, IPC.command, allowedOrigins, async ([value]) => {
      const command = parseCommand(value);
      return command === undefined ? { ok: false, error: '命令格式不对' } : this.run(command);
    });
    handleTrusted(ipcMain, IPC.capture, allowedOrigins, () => this.capture());
    handleTrusted(ipcMain, IPC.report, allowedOrigins, () => buildReport(this.hub));
    handleTrusted(ipcMain, IPC.bank, allowedOrigins, ([value]) => this.bank(value));
    handleTrusted(ipcMain, IPC.setScene, allowedOrigins, ([png, width, height, follow]) => {
      if (
        !(png instanceof Uint8Array) ||
        typeof width !== 'number' ||
        typeof height !== 'number' ||
        typeof follow !== 'boolean'
      ) {
        return { ok: false, error: '图片格式不对' };
      }
      return result(this.hub.setScene(png, follow, { width, height }));
    });
  }

  private async run(command: BoardCommand): Promise<CommandResult> {
    const hub = this.hub;
    switch (command.c) {
      case 'roster.set': {
        const parsed = parseRosterText(command.text);
        if (parsed.students.length === 0) return { ok: false, error: '名册里没有能用的行（每行"座号 姓名"）' };
        try {
          hub.setRoster({ className: command.className, students: parsed.students });
        } catch (error) {
          return { ok: false, error: (error as Error).message };
        }
        return parsed.errors.length === 0
          ? { ok: true }
          : { ok: false, error: `第 ${parsed.errors.map((e) => e.line).join('、')} 行没认出来，其余已保存` };
      }
      case 'lesson.start':
        this.resumable = false;
        return result(hub.startLesson(command.title));
      case 'lesson.resume':
        this.resumable = false;
        return hub.resumeUnfinished() ? { ok: true } : { ok: false, error: '没有可以接着上的课' };
      case 'lesson.end':
        return result(hub.endLesson());
      case 'join.confirm':
        return result(hub.confirmJoin(command.pendingId, command.accept));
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
        return result(
          hub.setTimer(command.seconds === null ? null : command.seconds * 1000, command.label ?? undefined),
        );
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
      case 'scene.clear':
        return result(hub.clearScene());
      case 'gateway.set': {
        const url = normalizeGatewayUrl(command.url);
        if (url === undefined) return { ok: false, error: '网关地址不对（要 http:// 或 https:// 开头）' };
        this.gatewaySettings = { url, token: command.token.trim() };
        this.gatewayStore.write(this.gatewaySettings);
        this.scheduleView();
        return { ok: true };
      }
      case 'window.mode':
        this.options.windows.setMode(command.mode);
        return { ok: true };
    }
  }

  /** 题库（课前备好的题）：替界面问网关。网关的错误变成一句给老师看的话。 */
  private async bank(value: unknown): Promise<BankAnswer> {
    const query = parseBankQuery(value);
    if (query === undefined) return { ok: false, error: '查询格式不对' };
    const settings = this.gatewaySettings;
    if (settings === undefined) return { ok: false, error: '先在开课页设置题库（网关地址和大屏令牌）' };
    try {
      const client = new GatewayClient(settings);
      switch (query.q) {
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
              stem: problem.stem.length > 120 ? `${problem.stem.slice(0, 119)}…` : problem.stem,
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

  /** 截屏题：截下面那一页（希沃白板、PPT），存进中枢，学生端按地址取图。 */
  private async capture(): Promise<CaptureResult | null> {
    const display = screen.getPrimaryDisplay();
    const width = Math.round(display.size.width * display.scaleFactor);
    const height = Math.round(display.size.height * display.scaleFactor);
    const png = await this.options.windows.hiddenWhile(async () => {
      const sources = await desktopCapturer.getSources({ types: ['screen'], thumbnailSize: { width, height } });
      const source = sources.find((candidate) => candidate.display_id === String(display.id)) ?? sources[0];
      return source?.thumbnail.isEmpty() === false ? source.thumbnail.toPNG() : undefined;
    });
    if (png === undefined) return null;
    const url = this.hub.files.put(png, 'png');
    this.lastCapture = { url, at: Date.now() };
    this.scheduleView();
    return { url, width, height };
  }

  private scheduleView(): void {
    if (this.viewTimer !== undefined) return;
    this.viewTimer = setTimeout(() => {
      this.viewTimer = undefined;
      const view = this.view();
      for (const window of this.options.windows.all()) window.webContents.send(IPC_EVENTS.view, view);
    }, VIEW_PUSH_MS);
  }

  /** 学生端的 view.frame：笔迹按 add / remove / clear 合并成当前的全部笔画，只在内存里（ADR-3）。 */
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
    if (this.viewTimer !== undefined) clearTimeout(this.viewTimer);
    await this.hub.close();
  }
}
