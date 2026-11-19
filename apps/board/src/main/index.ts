import { join } from 'node:path';
import { PROTOCOL_VERSION, SPEC_VERSION } from '@aiclass/classroom-protocol';
import { grayDark } from '@radix-ui/colors';
import { app, ipcMain, Menu, nativeTheme, protocol, session } from 'electron';
import { IPC, type BoardInfo } from '../shared/ipc-contract';
import { APP_ENTRY, APP_ORIGIN, APP_SCHEME_PRIVILEGES, registerAppProtocol } from './app-protocol';
import { BoardController } from './board/controller';
import { electronSecretBox } from './board/secret-box';
import { BoardWindows } from './board/windows';
import { handleTrusted } from './ipc';
import { hardenWebContents, lockDownSession, originOf } from './security';

const devServerUrl = app.isPackaged ? undefined : process.env['ELECTRON_RENDERER_URL'];
const devOrigin = devServerUrl === undefined ? undefined : originOf(devServerUrl);
const allowedOrigins = devOrigin === undefined ? [APP_ORIGIN] : [APP_ORIGIN, devOrigin];
const screenInches = Number(process.env['AICLASS_SCREEN_INCHES'] ?? (app.isPackaged ? 86 : Number.NaN));
const devEnv = (name: string): string | undefined => (app.isPackaged ? undefined : process.env[name]);
const headless = devEnv('AICLASS_HEADLESS') === '1';

let controller: BoardController | undefined;
let windows: BoardWindows | undefined;
let closing: Promise<void> | undefined;
let readyToQuit = false;

process.on('uncaughtException', (error) => console.error('[uncaught]', error));
process.on('unhandledRejection', (reason) => console.error('[unhandled rejection]', reason));

protocol.registerSchemesAsPrivileged([APP_SCHEME_PRIVILEGES]);
app.enableSandbox();

if (app.requestSingleInstanceLock()) {
  app.on('web-contents-created', (_event, contents) => hardenWebContents(contents, allowedOrigins));
  app.on('second-instance', () => windows?.focusCurrent());
  app.on('activate', () => windows?.focusCurrent());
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
  Menu.setApplicationMenu(
    process.platform === 'darwin'
      ? Menu.buildFromTemplate([{ role: 'appMenu' }, { role: 'editMenu' }, { role: 'windowMenu' }])
      : null,
  );
  if (headless) app.dock?.hide();
  lockDownSession(session.defaultSession, allowedOrigins);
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
  controller = await BoardController.create({
    dataDir: devEnv('AICLASS_DATA_DIR') ?? join(app.getPath('userData'), 'hub'),
    ...(port === undefined ? {} : { port: Number(port) }),
    ...(host === undefined ? {} : { host, addresses: [host] }),
    box: await electronSecretBox(),
    windows,
    selfCheck: !app.isPackaged,
  });
  const hub = controller.hub;
  registerAppProtocol(protocol, join(__dirname, '../renderer'), (path) => hub.files.get(path));
  handleTrusted(ipcMain, IPC.getInfo, allowedOrigins, (): BoardInfo => ({
    appVersion: app.getVersion(),
    electronVersion: process.versions.electron,
    chromeVersion: process.versions.chrome,
    platform: process.platform,
    protocolVersion: PROTOCOL_VERSION,
    specVersion: SPEC_VERSION,
  }));
  handleTrusted(ipcMain, IPC.surfaceBackground, allowedOrigins, ([value], event) => {
    if (typeof value !== 'string') return false;
    return windows?.setSurfaceBackground(event.sender.id, value) ?? false;
  });
  controller.register(ipcMain, allowedOrigins);
  windows.start();
}
