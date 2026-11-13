// 窗口、页面和会话的安全设置，按 Electron 官方安全清单（A 的 P22）。
// 这里只用 Electron 的类型，不在运行时引入 electron，方便单元测试。
import type { BrowserWindowConstructorOptions, Session, WebContents, WebFrameMain } from 'electron';

/** 每个窗口都必须用的页面选项。窗口一律经 secureWindowOptions 创建，不许单独改这几项。 */
export const SECURE_WEB_PREFERENCES = {
  contextIsolation: true,
  sandbox: true,
  nodeIntegration: false,
  nodeIntegrationInWorker: false,
  nodeIntegrationInSubFrames: false,
  webSecurity: true,
  allowRunningInsecureContent: false,
  experimentalFeatures: false,
  webviewTag: false,
  navigateOnDragDrop: false,
  safeDialogs: true,
  spellcheck: false,
} as const;

export type WindowOptions = Omit<BrowserWindowConstructorOptions, 'webPreferences'>;

export interface PageOptions {
  /** 预加载脚本的绝对路径。 */
  readonly preload: string;
  /** 只在开发时打开开发者工具；正式包里关掉。 */
  readonly devTools: boolean;
}

export function secureWindowOptions(options: WindowOptions, page: PageOptions): BrowserWindowConstructorOptions {
  if ('webPreferences' in options) throw new Error('webPreferences 只能由 secureWindowOptions 设置');
  return { ...options, webPreferences: { ...SECURE_WEB_PREFERENCES, preload: page.preload, devTools: page.devTools } };
}

/** `scheme://host[:port]`；解析不了或带账号密码的返回 undefined。 */
export function originOf(url: string): string | undefined {
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    return undefined;
  }
  if (parsed.username !== '' || parsed.password !== '') return undefined;
  // Node 的 URL 对自定义协议给出的 origin 是 "null"，所以自己拼。
  return `${parsed.protocol}//${parsed.host}`;
}

export function isAllowedUrl(url: string, allowedOrigins: readonly string[]): boolean {
  const origin = originOf(url);
  return origin !== undefined && allowedOrigins.includes(origin);
}

/** IPC 只接受我们自己页面的顶层框架发来的消息（安全清单第 17 条）。 */
export function isTrustedSender(
  frame: Pick<WebFrameMain, 'url' | 'parent'> | null | undefined,
  allowedOrigins: readonly string[],
): boolean {
  if (frame === null || frame === undefined || frame.parent !== null) return false;
  return isAllowedUrl(frame.url, allowedOrigins);
}

/** 每个页面：不开新窗口、不跳到别的地方、不嵌 webview（安全清单第 12～14 条）。 */
export function hardenWebContents(contents: WebContents, allowedOrigins: readonly string[]): void {
  contents.setWindowOpenHandler(() => ({ action: 'deny' }));
  contents.on('will-navigate', (event) => {
    if (!isAllowedUrl(event.url, allowedOrigins)) event.preventDefault();
  });
  contents.on('will-redirect', (event) => {
    if (!isAllowedUrl(event.url, allowedOrigins)) event.preventDefault();
  });
  contents.on('will-attach-webview', (event) => event.preventDefault());
}

/** 网络请求只能发往允许的来源（正式包里一个都没有）。 */
export const NETWORK_URL_PATTERNS = ['http://*/*', 'https://*/*', 'ws://*/*', 'wss://*/*'];

/** 默认会话：拒绝所有权限申请、不下载文件、界面不联网（安全清单第 5 条）。 */
export function lockDownSession(session: Session, allowedOrigins: readonly string[]): void {
  session.setPermissionRequestHandler((_contents, _permission, callback) => callback(false));
  session.setPermissionCheckHandler(() => false);
  session.setDevicePermissionHandler(() => false);
  session.on('will-download', (event) => event.preventDefault());
  session.webRequest.onBeforeRequest({ urls: NETWORK_URL_PATTERNS }, (details, callback) => {
    callback({ cancel: !isAllowedUrl(details.url, allowedOrigins) });
  });
}
