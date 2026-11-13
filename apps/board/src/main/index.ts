// 大屏端主进程的组装：安全设置 → 中枢 → 窗口 → IPC。业务都在 hub/ 和 board/ 里。
import { join } from 'node:path';
import { PROTOCOL_VERSION, SPEC_VERSION } from '@aiclass/classroom-protocol';
import { app, ipcMain, Menu, protocol, session } from 'electron';
import { IPC, type BoardInfo } from '../shared/ipc-contract';
import { APP_ENTRY, APP_ORIGIN, APP_SCHEME_PRIVILEGES, registerAppProtocol } from './app-protocol';
import { BoardController } from './board/controller';
import { electronSecretBox } from './board/secret-box';
import { BoardWindows } from './board/windows';
import { handleTrusted } from './ipc';
import { hardenWebContents, lockDownSession, originOf } from './security';

// 只有没打包时才认 Vite 开发服务器；打包后忽略这个环境变量，免得被人指向外部页面。
const devServerUrl = app.isPackaged ? undefined : process.env['ELECTRON_RENDERER_URL'];
const devOrigin = devServerUrl === undefined ? undefined : originOf(devServerUrl);
const allowedOrigins = devOrigin === undefined ? [APP_ORIGIN] : [APP_ORIGIN, devOrigin];
/** 屏幕对角线英寸：安装时选（默认 86）；开发时不按真实尺寸排版。 */
const screenInches = Number(process.env['AICLASS_SCREEN_INCHES'] ?? (app.isPackaged ? 86 : Number.NaN));
// 只给开发和端到端测试用的开关，打包后一律不认：不显示窗口、换数据目录、换中枢端口
const devEnv = (name: string): string | undefined => (app.isPackaged ? undefined : process.env[name]);
const headless = devEnv('AICLASS_HEADLESS') === '1';

let controller: BoardController | undefined;
let windows: BoardWindows | undefined;

// 主进程里没接住的异常只记日志、不弹窗：上课时一个模态的报错框会把整个大屏卡住（课堂状态以事件日志为准）
process.on('uncaughtException', (error) => console.error('[uncaught]', error));
process.on('unhandledRejection', (reason) => console.error('[unhandled rejection]', reason));

protocol.registerSchemesAsPrivileged([APP_SCHEME_PRIVILEGES]);
app.enableSandbox();

if (app.requestSingleInstanceLock()) {
  app.on('web-contents-created', (_event, contents) => hardenWebContents(contents, allowedOrigins));
  // 一台大屏只跑一个中枢：再打开一次就把已有的窗口叫到前面
  app.on('second-instance', () => windows?.focusCurrent());
  app.on('window-all-closed', () => app.quit());
  app.on('before-quit', () => {
    void controller?.close();
  });
  app.whenReady().then(start, (error: unknown) => {
    console.error(error);
    app.exit(1);
  });
} else {
  app.quit();
}

async function start(): Promise<void> {
  // Windows 上不要菜单栏；macOS 没有菜单就没有 ⌘Q、输入框里的 ⌘C / ⌘V（名册要粘贴进来）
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
    background: '#111113',
    headless,
  });
  const port = devEnv('AICLASS_HUB_PORT');
  const host = devEnv('AICLASS_HUB_HOST');
  controller = await BoardController.create({
    dataDir: devEnv('AICLASS_DATA_DIR') ?? join(app.getPath('userData'), 'hub'),
    ...(port === undefined ? {} : { port: Number(port) }),
    // 端到端测试只监听回环地址：不经过系统防火墙，也不会弹"允许传入连接"的对话框
    ...(host === undefined ? {} : { host, addresses: [host] }),
    box: electronSecretBox(),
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
  controller.register(ipcMain, allowedOrigins);
  windows.setMode('full');
}
