import { slate, slateDark } from '@radix-ui/colors';
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { PROTOCOL_VERSION, SPEC_VERSION } from '@aiclass/classroom-protocol';
import {
  app,
  BrowserWindow,
  ipcMain,
  Menu,
  nativeImage,
  nativeTheme,
  powerMonitor,
  protocol,
  session,
  shell,
  Tray,
} from 'electron';
import type { CommandResult } from '../shared/commands';
import { IPC, type BoardInfo } from '../shared/ipc-contract';
import { APP_ENTRY, APP_ORIGIN, APP_SCHEME_PRIVILEGES, registerAppProtocol } from './app-protocol';
import { createBoardAutoUpdater, resolveUpdateFeedUrl, type BoardAutoUpdater } from './auto-update';
import { BoardController } from './board/controller';
import { electronSecretBox } from './board/secret-box';
import { BoardWindows } from './board/windows';
import { RollingLogger } from './diagnostics';
import { GatewaySettingsStore } from './gateway/settings';
import { recordGpuCrash, shouldDisableHardwareAcceleration } from './gpu-fallback';
import { SecureJsonFile, type SecretBox } from './hub/store/secure-file';
import { handleTrusted } from './ipc';
import { V2ClassroomAdapter } from './realtime/v2-adapter';
import { RealtimeClassroomClient, type V2AuthSession } from './realtime/v2-client';
import { hardenWebContents, lockDownSession, originOf, secureWindowOptions } from './security';

interface StoredV2Access {
  readonly origin: string;
  readonly session: V2AuthSession;
}

const devServerUrl = app.isPackaged ? undefined : process.env['ELECTRON_RENDERER_URL'];
const devOrigin = devServerUrl === undefined ? undefined : originOf(devServerUrl);
const allowedOrigins = devOrigin === undefined ? [APP_ORIGIN] : [APP_ORIGIN, devOrigin];
const screenInches = Number(process.env['AICLASS_SCREEN_INCHES'] ?? (app.isPackaged ? 86 : Number.NaN));
const devEnv = (name: string): string | undefined => (app.isPackaged ? undefined : process.env[name]);
const headless = devEnv('AICLASS_HEADLESS') === '1';

let controller: BoardController | undefined;
let windows: BoardWindows | undefined;
let cloudSetup: BrowserWindow | undefined;
let tray: Tray | undefined;
let closing: Promise<void> | undefined;
let readyToQuit = false;
let logger: RollingLogger | undefined;
let updater: BoardAutoUpdater | undefined;
let softwareGpuFallbackActive = false;
const gpuFallbackPath = join(app.getPath('userData'), 'gpu-fallback.json');

function v2AccessFile(dataDir: string, box: SecretBox): SecureJsonFile<StoredV2Access> {
  return new SecureJsonFile(join(dataDir, 'v2-classroom.bin'), box);
}

process.on('uncaughtException', (error) => {
  logger?.log('error', 'uncaughtException', error);
  console.error('[uncaught]', error);
});
process.on('unhandledRejection', (reason) => {
  logger?.log('error', 'unhandledRejection', reason);
  console.error('[unhandled rejection]', reason);
});

protocol.registerSchemesAsPrivileged([APP_SCHEME_PRIVILEGES]);
if (process.platform === 'win32') {
  app.setAppUserModelId('com.aiclass.board');
  app.commandLine.appendSwitch('disable-features', 'CalculateNativeWinOcclusion');
  if (shouldDisableHardwareAcceleration(gpuFallbackPath)) {
    softwareGpuFallbackActive = true;
    app.disableHardwareAcceleration();
  }
}
app.enableSandbox();

if (app.requestSingleInstanceLock()) {
  app.on('web-contents-created', (_event, contents) => hardenWebContents(contents, allowedOrigins));
  const focusCurrent = () => {
    if (cloudSetup !== undefined) {
      if (cloudSetup.isMinimized()) cloudSetup.restore();
      cloudSetup.show();
      cloudSetup.focus();
      return;
    }
    windows?.focusCurrent();
  };
  app.on('second-instance', focusCurrent);
  app.on('activate', focusCurrent);
  app.on('window-all-closed', () => app.quit());
  app.on('before-quit', (event) => {
    updater?.dispose();
    updater = undefined;
    tray?.destroy();
    tray = undefined;
    windows?.prepareToQuit();
    if (controller === undefined || readyToQuit) {
      windows?.dispose();
      return;
    }
    event.preventDefault();
    closing ??= Promise.race([
      controller.close().catch((error: unknown) => console.error('[board shutdown]', error)),
      new Promise<void>((resolve) => setTimeout(resolve, 3_000)),
    ]).finally(() => {
      readyToQuit = true;
      app.quit();
    });
  });
  void app
    .whenReady()
    .then(start)
    .catch((error: unknown) => {
      console.error(error);
      app.exit(1);
    });
} else {
  app.quit();
}

async function start(): Promise<void> {
  if (process.platform === 'darwin' && !app.isPackaged) {
    const logo = nativeImage.createFromPath(join(__dirname, '../../build/icon.png'));
    if (!logo.isEmpty()) app.dock?.setIcon(logo);
  }
  const dataDir = devEnv('AICLASS_DATA_DIR') ?? join(app.getPath('userData'), 'hub');
  logger = new RollingLogger(join(app.getPath('userData'), 'logs'));
  if (softwareGpuFallbackActive) logger.log('warn', 'gpu-fallback.enabled-at-startup');
  app.on('child-process-gone', (_event, details) => {
    if (details.reason !== 'clean-exit') {
      logger?.log('error', 'child-process-gone', {
        type: details.type,
        reason: details.reason,
        exitCode: details.exitCode,
      });
      if (process.platform === 'win32' && details.type === 'GPU') {
        const result = recordGpuCrash(gpuFallbackPath);
        if (result.fallbackActivated) {
          logger?.log('warn', 'gpu-fallback.activated', { recentCrashes: result.recentCrashes });
        }
      }
    }
  });
  powerMonitor.on('resume', () => {
    logger?.log('info', 'power.resume');
    controller?.syncAfterWake();
  });
  const box = await electronSecretBox();
  Menu.setApplicationMenu(
    process.platform === 'darwin'
      ? Menu.buildFromTemplate([{ role: 'appMenu' }, { role: 'editMenu' }, { role: 'windowMenu' }])
      : null,
  );
  lockDownSession(session.defaultSession, allowedOrigins);
  handleTrusted(ipcMain, IPC.surfaceBackground, allowedOrigins, ([value], event) => {
    if (typeof value !== 'string') return false;
    if (cloudSetup?.webContents === event.sender && /^#[0-9a-f]{6}$/i.test(value)) {
      cloudSetup.setBackgroundColor(value);
      return true;
    }
    return windows?.setSurfaceBackground(event.sender.id, value) ?? false;
  });

  if (process.argv.includes('--configure-cloud')) {
    await openCloudSetup(dataDir, box);
    return;
  }

  const accessFile = v2AccessFile(dataDir, box);
  const stored = await accessFile.read();
  if (app.isPackaged && stored === undefined) {
    await openCloudSetup(dataDir, box);
    return;
  }

  windows = new BoardWindows({
    entry: devServerUrl ?? APP_ENTRY,
    preload: join(__dirname, '../preload/index.js'),
    devTools: !app.isPackaged,
    screenInches: Number.isFinite(screenInches) ? screenInches : undefined,
    background: nativeTheme.shouldUseDarkColors ? slateDark.slate1 : slate.slate3,
    headless,
    onRendererGone: (kind, details) => logger?.log('error', 'render-process-gone', { kind, ...details }),
  });

  const classroom =
    stored === undefined
      ? undefined
      : new V2ClassroomAdapter(stored.origin, stored.session, (refreshed) => {
          void accessFile.write({ origin: stored.origin, session: refreshed });
          void GatewaySettingsStore.open(dataDir, box, true).then((gw) =>
            gw.write({ url: stored.origin, token: refreshed.accessToken }),
          );
        });

  const updateFeedUrl = resolveUpdateFeedUrl({
    explicitUrl: process.env['AICLASS_UPDATE_URL'] ?? import.meta.env.MAIN_VITE_UPDATE_URL,
    classroomOrigin:
      stored?.origin ?? process.env['AICLASS_CLASSROOM_ORIGIN'] ?? import.meta.env.MAIN_VITE_CLASSROOM_ORIGIN,
  });
  updater = createBoardAutoUpdater({
    enabled: app.isPackaged && process.platform === 'win32' && !headless,
    feedUrl: updateFeedUrl,
    logger,
  });

  controller = await BoardController.create({
    dataDir,
    ...(classroom === undefined ? {} : { classroom }),
    box,
    windows,
    selfCheck: !app.isPackaged,
    appVersion: app.getVersion(),
    getUpdateState: () => updater?.state() ?? { supported: false, status: 'idle' },
    onCheckUpdate: () =>
      updater?.checkNow() ?? Promise.resolve({ ok: false, error: '当前运行环境暂不支持自动检查更新' }),
    onInstallUpdate: () => updater?.installNow() ?? { ok: false, error: '当前没有可安装的新版本' },
    onOpenLogs: () => {
      if (!logger) return Promise.resolve({ ok: false, error: '日志文件尚未初始化' });
      logger.log('info', 'logs.opened');
      shell.showItemInFolder(logger.logFile);
      return Promise.resolve({ ok: true });
    },
    onSwitchAccount: () => {
      app.relaunch({
        args: [...process.argv.slice(1).filter((arg) => arg !== '--configure-cloud'), '--configure-cloud'],
      });
      app.quit();
      return Promise.resolve({ ok: true });
    },
  });
  const activeController = controller;
  updater.onChange(() => {
    activeController.notifyViewChanged();
    refreshWindowsTrayMenu();
  });
  registerAppProtocol(
    protocol,
    join(__dirname, '../renderer'),
    (path) => activeController.resolveResource(path),
    devOrigin,
  );
  handleTrusted(ipcMain, IPC.getInfo, allowedOrigins, (): BoardInfo => ({
    appVersion: app.getVersion(),
    electronVersion: process.versions.electron,
    chromeVersion: process.versions.chrome,
    platform: process.platform,
    protocolVersion: PROTOCOL_VERSION,
    specVersion: SPEC_VERSION,
  }));
  controller.register(ipcMain, allowedOrigins);
  windows.start();
  if (process.platform === 'win32' && !headless) {
    setupWindowsTray();
  }
  if (!headless) {
    const handle = setTimeout(() => {
      windows?.warm('capture');
    }, 400);
    handle.unref();
  }
}

function refreshWindowsTrayMenu(): void {
  if (!tray) return;
  const version = app.getVersion();
  const update = updater?.state();
  const showAll = () => {
    windows?.focusCurrent();
  };
  const items: Electron.MenuItemConstructorOptions[] = [
    { label: `AIClass 课堂大屏 v${version}`, enabled: false },
    { type: 'separator' },
    { label: '显示课堂与控制条', click: showAll },
    {
      label: '重置控制条位置（居中）',
      click: () => {
        windows?.anchorToolbar('center');
        windows?.open('toolbar');
      },
    },
  ];
  if (update?.supported) {
    if (update.status === 'downloaded' && update.version) {
      items.push({
        label: `重启并更新至 v${update.version}`,
        enabled: !(controller?.isLessonLive() ?? false),
        click: () => {
          if (!(controller?.isLessonLive() ?? false)) updater?.installNow();
        },
      });
    } else {
      items.push({
        label: update.status === 'checking' ? '正在检查更新…' : '检查更新',
        enabled: update.status !== 'checking' && update.status !== 'downloading',
        click: () => {
          void updater?.checkNow();
        },
      });
    }
  }
  items.push({ type: 'separator' }, { label: '退出 AIClass 课堂大屏', click: () => app.quit() });
  tray.setContextMenu(Menu.buildFromTemplate(items));
}

function setupWindowsTray(): void {
  if (tray !== undefined) return;
  const iconPath = app.isPackaged ? join(process.resourcesPath, 'icon.ico') : join(__dirname, '../../build/icon.ico');
  const icon = existsSync(iconPath) ? nativeImage.createFromPath(iconPath) : nativeImage.createEmpty();
  tray = new Tray(icon);
  tray.setToolTip(`AIClass 课堂大屏 v${app.getVersion()}`);
  const showAll = () => {
    windows?.focusCurrent();
  };
  tray.on('click', showAll);
  tray.on('double-click', showAll);
  refreshWindowsTrayMenu();
}

async function openCloudSetup(dataDir: string, box: SecretBox): Promise<void> {
  registerAppProtocol(protocol, join(__dirname, '../renderer'));
  let connecting = false;
  const setup = new BrowserWindow(
    secureWindowOptions(
      {
        width: 380,
        height: 392,
        minWidth: 380,
        minHeight: 356,
        titleBarStyle: 'hidden',
        ...(process.platform === 'win32' && {
          titleBarOverlay: {
            color: '#00000000',
            symbolColor: nativeTheme.shouldUseDarkColors ? slateDark.slate12 : slate.slate12,
            height: 32,
          },
        }),
        roundedCorners: true,
        hasShadow: true,
        autoHideMenuBar: true,
        show: false,
        title: 'AIClass · 登录云课堂',
      },
      { preload: join(__dirname, '../preload/index.js'), devTools: !app.isPackaged },
    ),
  );
  cloudSetup = setup;
  setup.on('closed', () => (cloudSetup = undefined));
  setup.once('ready-to-show', () => setup.show());
  handleTrusted(
    ipcMain,
    IPC.connectCloud,
    allowedOrigins,
    async ([usernameRaw, passwordRaw], event): Promise<CommandResult> => {
      if (event.sender !== setup.webContents || connecting) return { ok: false, error: '登录正在处理' };
      const username = typeof usernameRaw === 'string' ? usernameRaw.trim() : '';
      const password = typeof passwordRaw === 'string' ? passwordRaw : '';
      if (!username || password.length < 6) {
        return { ok: false, error: '请输入教师账号与至少 6 位登录密码' };
      }
      const envOrigin = process.env['AICLASS_CLASSROOM_ORIGIN'] ?? import.meta.env.MAIN_VITE_CLASSROOM_ORIGIN;
      const cloudOrigin = envOrigin?.trim().replace(/\/+$/, '');
      if (!cloudOrigin || !/^https?:\/\//.test(cloudOrigin)) {
        return { ok: false, error: '请先通过环境变量 AICLASS_CLASSROOM_ORIGIN 或 .env.local 配置云课堂地址' };
      }
      connecting = true;
      try {
        const client = new RealtimeClassroomClient(cloudOrigin);
        const authSession = await client.login(username, password);
        await (
          await GatewaySettingsStore.open(dataDir, box, true)
        ).write({ url: cloudOrigin, token: authSession.accessToken });
        await v2AccessFile(dataDir, box).write({ origin: cloudOrigin, session: authSession });
        app.relaunch({
          args: process.argv.slice(1).filter((arg) => arg !== '--configure-cloud'),
        });
        app.quit();
        return { ok: true };
      } catch (error) {
        return {
          ok: false,
          error:
            error instanceof Error && error.message === 'invalid_credentials'
              ? '账号或密码不正确'
              : '无法连接云课堂服务器，请检查网络后重试',
        };
      } finally {
        connecting = false;
      }
    },
  );
  await setup.loadURL(`${devServerUrl ?? APP_ENTRY}#cloud-setup`);
}
