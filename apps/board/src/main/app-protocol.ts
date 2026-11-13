// 界面从 app://board/ 加载打包进来的文件，不用 file://（安全清单第 18 条）。
import { readFile } from 'node:fs/promises';
import nodePath from 'node:path';
import type { CustomScheme, Protocol } from 'electron';
import { cspFor } from './csp';

export const APP_SCHEME = 'app';
export const APP_HOST = 'board';
export const APP_ORIGIN = `${APP_SCHEME}://${APP_HOST}`;
export const APP_ENTRY = `${APP_ORIGIN}/index.html`;

/**
 * 要在 app ready 之前登记：standard 让页面有正常的 origin，secure 让它算安全上下文；
 * Vite 打出来的 <script type="module" crossorigin> 按 CORS 方式取文件，所以开 corsEnabled
 * （响应里不带 Access-Control-Allow-Origin，别的来源照样读不到）。第一次真机运行时确认能加载。
 */
export const APP_SCHEME_PRIVILEGES: CustomScheme = {
  scheme: APP_SCHEME,
  privileges: { standard: true, secure: true, supportFetchAPI: true, corsEnabled: true, codeCache: true },
};

const MIME_TYPES: Readonly<Record<string, string>> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.webp': 'image/webp',
  '.woff2': 'font/woff2',
};

export interface AppFile {
  readonly path: string;
  readonly mime: string;
}

/**
 * app://board/<路径> → 打包目录里的文件。别的 host、越出目录、不认识的文件类型都返回 undefined。
 * pathImpl 可换成 path.win32，好在 macOS 上测 Windows 的路径规则。
 */
export function resolveAppFile(rootDir: string, requestUrl: string, pathImpl = nodePath): AppFile | undefined {
  let url: URL;
  try {
    url = new URL(requestUrl);
  } catch {
    return undefined;
  }
  if (url.protocol !== `${APP_SCHEME}:` || url.host !== APP_HOST || url.username !== '' || url.password !== '') {
    return undefined;
  }
  let pathname: string;
  try {
    pathname = decodeURIComponent(url.pathname);
  } catch {
    return undefined;
  }
  if (pathname.includes('\0')) return undefined;
  const relative = pathname.replace(/^\/+/, '') || 'index.html';
  const root = pathImpl.resolve(rootDir);
  const target = pathImpl.resolve(root, relative);
  if (!target.startsWith(root + pathImpl.sep)) return undefined;
  const mime = MIME_TYPES[pathImpl.extname(target).toLowerCase()];
  return mime === undefined ? undefined : { path: target, mime };
}

export function appResponseHeaders(mime: string): Record<string, string> {
  return {
    'content-type': mime,
    'content-security-policy': cspFor('prod', 'header'),
    'x-content-type-options': 'nosniff',
    'cross-origin-opener-policy': 'same-origin',
    'referrer-policy': 'no-referrer',
  };
}

/** 中枢存的图片（截屏题的配图、学生的照片）：app://board/files/<sha256>.<扩展名>。 */
export type HubFileResolver = (path: string) => { readonly bytes: Buffer; readonly mime: string } | undefined;

export function registerAppProtocol(
  protocol: Pick<Protocol, 'handle'>,
  rootDir: string,
  hubFiles?: HubFileResolver,
): void {
  protocol.handle(APP_SCHEME, async (request) => {
    const url = new URL(request.url);
    if (hubFiles !== undefined && url.host === APP_HOST && url.pathname.startsWith('/files/')) {
      const hubFile = hubFiles(url.pathname);
      return hubFile === undefined
        ? new Response('Not found', { status: 404 })
        : new Response(hubFile.bytes, { status: 200, headers: appResponseHeaders(hubFile.mime) });
    }
    const file = resolveAppFile(rootDir, request.url);
    if (file === undefined) return new Response('Not found', { status: 404 });
    try {
      return new Response(await readFile(file.path), { status: 200, headers: appResponseHeaders(file.mime) });
    } catch {
      return new Response('Not found', { status: 404 });
    }
  });
}
