import type { BrowserWindowConstructorOptions, Session, WebContents, WebFrameMain } from 'electron';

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
  readonly preload: string;
  readonly devTools: boolean;
}

export function secureWindowOptions(options: WindowOptions, page: PageOptions): BrowserWindowConstructorOptions {
  if ('webPreferences' in options) throw new Error('webPreferences 只能由 secureWindowOptions 设置');
  return { ...options, webPreferences: { ...SECURE_WEB_PREFERENCES, preload: page.preload, devTools: page.devTools } };
}

export function originOf(url: string): string | undefined {
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    return undefined;
  }
  if (parsed.username !== '' || parsed.password !== '') return undefined;
  return `${parsed.protocol}//${parsed.host}`;
}

export function isAllowedUrl(url: string, allowedOrigins: readonly string[]): boolean {
  const origin = originOf(url);
  return origin !== undefined && allowedOrigins.includes(origin);
}

export function isTrustedSender(
  frame: Pick<WebFrameMain, 'url' | 'parent'> | null | undefined,
  allowedOrigins: readonly string[],
): boolean {
  if (frame === null || frame === undefined || frame.parent !== null) return false;
  return isAllowedUrl(frame.url, allowedOrigins);
}

export function hardenWebContents(contents: WebContents, allowedOrigins: readonly string[]): void {
  contents.on('dom-ready', () => {
    void Promise.resolve(contents.setVisualZoomLevelLimits?.(1, 1)).catch(() => {});
  });
  contents.setWindowOpenHandler(() => ({ action: 'deny' }));
  contents.on('will-navigate', (event) => {
    if (!isAllowedUrl(event.url, allowedOrigins)) event.preventDefault();
  });
  contents.on('will-redirect', (event) => {
    if (!isAllowedUrl(event.url, allowedOrigins)) event.preventDefault();
  });
  contents.on('will-attach-webview', (event) => event.preventDefault());
  contents.on('context-menu', (event, params) => {
    if (!params?.isEditable) event.preventDefault();
  });
}

export const NETWORK_URL_PATTERNS = ['http://*/*', 'https://*/*', 'ws://*/*', 'wss://*/*'];

export function isAllowedNetworkUrl(url: string, allowedOrigins: readonly string[]): boolean {
  const origin = originOf(url);
  if (origin === undefined) return false;
  const httpOrigin = origin.replace(/^ws:/, 'http:').replace(/^wss:/, 'https:');
  return allowedOrigins.includes(origin) || allowedOrigins.includes(httpOrigin);
}

export function lockDownSession(session: Session, allowedOrigins: readonly string[]): void {
  session.setPermissionRequestHandler((_contents, _permission, callback) => callback(false));
  session.setPermissionCheckHandler(() => false);
  session.setDevicePermissionHandler(() => false);
  session.on('will-download', (event) => event.preventDefault());
  session.webRequest.onBeforeRequest({ urls: NETWORK_URL_PATTERNS }, (details, callback) => {
    callback({ cancel: !isAllowedNetworkUrl(details.url, allowedOrigins) });
  });
}
