import { join } from 'node:path';
import { PROTOCOL_VERSION, SPEC_VERSION } from '@aiclass/classroom-protocol';
import { grayDark } from '@radix-ui/colors';
import { app, BrowserWindow, ipcMain, Menu, nativeTheme, protocol, session } from 'electron';
import type { CommandResult } from '../shared/commands';
import { IPC, type BoardInfo } from '../shared/ipc-contract';
import { APP_ENTRY, APP_ORIGIN, APP_SCHEME_PRIVILEGES, registerAppProtocol } from './app-protocol';
import { BoardController } from './board/controller';
import { classroomAccessFile, migrateLocalClassroom } from './board/cloud-migration';
import { electronSecretBox } from './board/secret-box';
import { BoardWindows } from './board/windows';
import { GatewayClient, GatewayError } from './gateway/client';
import { GatewaySettingsStore } from './gateway/settings';
import { CloudClassroomClient } from './hub/cloud-client';
import type { SecretBox } from './hub/store/secure-file';
import { handleTrusted } from './ipc';
import { hardenWebContents, lockDownSession, originOf, secureWindowOptions } from './security';

const cloudOriginDefault = 'https://134.175.143.14';
const devServerUrl = app.isPackaged ? undefined : process.env['ELECTRON_RENDERER_URL'];
const devOrigin = devServerUrl === undefined ? undefined : originOf(devServerUrl);
const allowedOrigins = devOrigin === undefined ? [APP_ORIGIN] : [APP_ORIGIN, devOrigin];
const screenInches = Number(process.env['AICLASS_SCREEN_INCHES'] ?? (app.isPackaged ? 86 : Number.NaN));
const devEnv = (name: string): string | undefined => (app.isPackaged ? undefined : process.env[name]);
const headless = devEnv('AICLASS_HEADLESS') === '1';

let controller: BoardController | undefined;
let windows: BoardWindows | undefined;
let cloudSetup: BrowserWindow | undefined;
let closing: Promise<void> | undefined;
let readyToQuit = false;

process.on('uncaughtException', (error) => console.error('[uncaught]', error));
process.on('unhandledRejection', (reason) => console.error('[unhandled rejection]', reason));

protocol.registerSchemesAsPrivileged([APP_SCHEME_PRIVILEGES]);
app.enableSandbox();

if (app.requestSingleInstanceLock()) {
  app.on('web-contents-created', (_event, contents) => hardenWebContents(contents, allowedOrigins));
  const focusCurrent = () => (cloudSetup === undefined ? windows?.focusCurrent() : cloudSetup.focus());
  app.on('second-instance', focusCurrent);
  app.on('activate', focusCurrent);
  app.on('window-all-closed', () => app.quit());
  app.on('before-quit', (event) => {
    windows?.prepareToQuit();
    if (controller === undefined || readyToQuit) {
      windows?.dispose();
      return;
    }
    event.preventDefault();
    closing ??= controller
      .close()
      .catch((error: unknown) => console.error('[board shutdown]', error))
      .finally(() => {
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
  const dataDir = devEnv('AICLASS_DATA_DIR') ?? join(app.getPath('userData'), 'hub');
  const migration = process.argv.find((argument) => argument.startsWith('--migrate-local-classroom='));
  if (migration !== undefined) app.dock?.hide();
  const box = await electronSecretBox();
  const cloudOrigin = process.env['AICLASS_CLASSROOM_ORIGIN'];
  const cloudToken = process.env['AICLASS_CLASSROOM_TEACHER_TOKEN'];
  if (migration !== undefined) {
    const mode = migration.slice('--migrate-local-classroom='.length);
    if (mode !== 'plan' && mode !== 'apply') throw new Error('迁移模式应为 plan 或 apply');
    const gatewayOrigin = process.env['AICLASS_MIGRATION_GATEWAY_URL'] ?? cloudOrigin;
    const gatewayToken = process.env['AICLASS_MIGRATION_GATEWAY_TOKEN'];
    if (!cloudOrigin || !cloudToken || !gatewayOrigin || !gatewayToken || new URL(gatewayOrigin).protocol !== 'https:')
      throw new Error('迁移需要云课堂 HTTPS 地址、教师凭据和网关大屏凭据');
    console.log(
      JSON.stringify(
        await migrateLocalClassroom({
          dataDir,
          box,
          classroom: { origin: cloudOrigin, token: cloudToken },
          gateway: { url: gatewayOrigin, token: gatewayToken },
          apply: mode === 'apply',
        }),
      ),
    );
    app.quit();
    return;
  }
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
  const local = process.argv.includes('--local-classroom');
  const access = local
    ? undefined
    : cloudToken === undefined
      ? await classroomAccessFile(dataDir, box).read()
      : { origin: cloudOrigin ?? cloudOriginDefault, token: cloudToken };
  if (app.isPackaged && !local && access === undefined) {
    await openCloudSetup(dataDir, box);
    return;
  }
  windows = new BoardWindows({
    entry: devServerUrl ?? APP_ENTRY,
    preload: join(__dirname, '../preload/index.js'),
    devTools: !app.isPackaged,
    screenInches: Number.isFinite(screenInches) ? screenInches : undefined,
    background: nativeTheme.shouldUseDarkColors ? grayDark.gray1 : '#ffffff',
    headless,
  });
  const port = devEnv('AICLASS_HUB_PORT');
  const host = devEnv('AICLASS_HUB_HOST');
  const cloud = access === undefined ? undefined : new CloudClassroomClient(access.origin, access.token);
  controller = await BoardController.create({
    dataDir,
    ...(port === undefined ? {} : { port: Number(port) }),
    ...(host === undefined ? {} : { host, addresses: [host] }),
    ...(cloud === undefined ? {} : { cloud }),
    box,
    windows,
    selfCheck: !app.isPackaged,
  });
  const activeController = controller;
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
  if (!headless) {
    const warm = setTimeout(() => windows?.warmCapture(), 600);
    warm.unref();
  }
}

async function openCloudSetup(dataDir: string, box: SecretBox): Promise<void> {
  registerAppProtocol(protocol, join(__dirname, '../renderer'));
  let connecting = false;
  const setup = new BrowserWindow(
    secureWindowOptions(
      { width: 520, height: 450, minWidth: 400, minHeight: 390, show: false, title: 'AIClass · 连接云课堂' },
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
    async ([teacher, gateway], event): Promise<CommandResult> => {
      if (event.sender !== setup.webContents || connecting) return { ok: false, error: '连接正在处理' };
      if (typeof teacher !== 'string' || !/^[A-Za-z0-9_-]{32,128}$/.test(teacher))
        return { ok: false, error: '请检查教师凭据' };
      if (typeof gateway !== 'string' || !/^[!-~]{16,256}$/.test(gateway))
        return { ok: false, error: '请检查大屏网关凭据' };
      connecting = true;
      try {
        const classroom = new CloudClassroomClient(cloudOriginDefault, teacher);
        await classroom.refresh();
        const status = classroom.view().classroomConnection;
        if (status !== 'connected')
          return {
            ok: false,
            error: status === 'unauthorized' ? '教师凭据未通过验证' : '暂时连不上云课堂，请检查网络后重试',
          };
        const settings = { url: cloudOriginDefault, token: gateway };
        await new GatewayClient(settings).archiveIndex(0);
        await (await GatewaySettingsStore.open(dataDir, box, true)).write(settings);
        await classroomAccessFile(dataDir, box).write({ origin: cloudOriginDefault, token: teacher });
        app.relaunch({
          args: process.argv.slice(1).filter((arg) => arg !== '--configure-cloud' && arg !== '--local-classroom'),
        });
        app.quit();
        return { ok: true };
      } catch (error) {
        return {
          ok: false,
          error:
            error instanceof GatewayError
              ? '大屏网关凭据未通过验证，请检查凭据或网络后重试'
              : '暂时无法保存课堂连接，请重试',
        };
      } finally {
        connecting = false;
      }
    },
  );
  await setup.loadURL(`${devServerUrl ?? APP_ENTRY}#cloud-setup`);
}
