import { readFile } from 'node:fs/promises';
import nodePath from 'node:path';
import type { CustomScheme, Protocol } from 'electron';
import { cspFor } from './csp';

export const APP_SCHEME = 'app';
export const APP_HOST = 'board';
export const APP_ORIGIN = `${APP_SCHEME}://${APP_HOST}`;
export const APP_ENTRY = `${APP_ORIGIN}/index.html`;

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

export function appResponseHeaders(
  mime: string,
  options?: { immutable?: boolean; corsOrigin?: string },
): Record<string, string> {
  return {
    'content-type': mime,
    'content-security-policy': cspFor('prod', 'header'),
    'x-content-type-options': 'nosniff',
    'cross-origin-opener-policy': 'same-origin',
    'referrer-policy': 'no-referrer',
    ...(options?.immutable === true
      ? { 'cache-control': 'public, max-age=31536000, immutable' }
      : options?.immutable === false
        ? { 'cache-control': 'no-store' }
        : {}),
    ...(options?.corsOrigin ? { 'access-control-allow-origin': options.corsOrigin } : {}),
  };
}

export interface DynamicAppResource {
  readonly bytes: Buffer;
  readonly mime: string;
  readonly immutable?: boolean;
}

export type HubFileResolver = (
  path: string,
) => DynamicAppResource | undefined | Promise<DynamicAppResource | undefined>;

export function registerAppProtocol(
  protocol: Pick<Protocol, 'handle'>,
  rootDir: string,
  hubFiles?: HubFileResolver,
  corsOrigin?: string,
): void {
  protocol.handle(APP_SCHEME, async (request) => {
    const url = new URL(request.url);
    if (
      hubFiles !== undefined &&
      url.host === APP_HOST &&
      (url.pathname.startsWith('/files/') ||
        url.pathname.startsWith('/capture-frame/') ||
        url.pathname.startsWith('/archive/'))
    ) {
      const hubFile = await hubFiles(url.pathname);
      return hubFile === undefined
        ? new Response('Not found', { status: 404 })
        : new Response(hubFile.bytes, {
            status: 200,
            headers: appResponseHeaders(hubFile.mime, {
              immutable: hubFile.immutable ?? !url.pathname.startsWith('/capture-frame/'),
              ...(corsOrigin ? { corsOrigin } : {}),
            }),
          });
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
