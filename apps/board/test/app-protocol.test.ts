import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import type { Protocol } from 'electron';
import { afterAll, describe, expect, it } from 'vitest';
import { cspFor } from '../src/main/csp';
import {
  APP_ENTRY,
  APP_SCHEME_PRIVILEGES,
  appResponseHeaders,
  registerAppProtocol,
  resolveAppFile,
} from '../src/main/app-protocol';

const ROOT = '/opt/aiclass/out/renderer';

describe('app:// → 打包目录里的文件', () => {
  it('入口和资源', () => {
    expect(resolveAppFile(ROOT, APP_ENTRY)).toEqual({ path: `${ROOT}/index.html`, mime: 'text/html; charset=utf-8' });
    expect(resolveAppFile(ROOT, 'app://board/')?.path).toBe(`${ROOT}/index.html`);
    expect(resolveAppFile(ROOT, 'app://board/assets/index-abc.js')?.mime).toBe('text/javascript; charset=utf-8');
    expect(resolveAppFile(ROOT, 'app://board/assets/index-abc.css')?.mime).toBe('text/css; charset=utf-8');
  });

  it('网址里的 .. 被浏览器规则收在根目录里', () => {
    expect(resolveAppFile(ROOT, 'app://board/../../index.html')?.path).toBe(`${ROOT}/index.html`);
  });

  it.each([
    'app://board/..%2f..%2fsecrets.json',
    'app://board/assets%2f..%2f..%2f..%2fsecrets.json',
    'app://board/%00index.html',
    'app://board/%E0%A4%A.js',
    'app://other/index.html',
    'app://user:pw@board/index.html',
    'https://board/index.html',
    'app://board/config.env',
    'app://board/assets/index.js.map',
  ])('拒绝 %s', (url) => {
    expect(resolveAppFile(ROOT, url)).toBeUndefined();
  });

  it('Windows：反斜杠、盘符、网络路径都不能越出目录', () => {
    const root = 'C:\\Program Files\\AIClass\\resources\\out\\renderer';
    expect(resolveAppFile(root, 'app://board/assets/a.js', path.win32)?.path).toBe(`${root}\\assets\\a.js`);
    for (const url of [
      'app://board/..%5c..%5cevil.js',
      'app://board/assets%5c..%5c..%5c..%5cevil.js',
      'app://board/C:%5cWindows%5cevil.js',
      'app://board/%5c%5cserver%5cshare%5cevil.js',
    ]) {
      expect(resolveAppFile(root, url, path.win32), url).toBeUndefined();
    }
  });

  it('登记成标准、安全的协议，且不绕过内容安全策略', () => {
    expect(APP_SCHEME_PRIVILEGES.privileges).toMatchObject({ standard: true, secure: true });
    expect(APP_SCHEME_PRIVILEGES.privileges).not.toHaveProperty('bypassCSP');
  });

  it('响应头带正式的内容安全策略和 nosniff', () => {
    expect(appResponseHeaders('text/html; charset=utf-8')).toMatchObject({
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy': cspFor('prod', 'header'),
      'x-content-type-options': 'nosniff',
    });
  });
});

describe('协议处理器', () => {
  const dir = mkdtempSync(path.join(tmpdir(), 'aiclass-board-'));
  writeFileSync(path.join(dir, 'index.html'), '<!doctype html><title>t</title>');
  afterAll(() => rmSync(dir, { recursive: true, force: true }));

  let handler: ((request: { url: string }) => Promise<Response>) | undefined;
  const protocol: Pick<Protocol, 'handle'> = {
    handle: (_scheme, fn) => {
      handler = fn as unknown as typeof handler;
    },
  };
  registerAppProtocol(protocol, dir);

  it('读得到的文件返回 200 和安全响应头', async () => {
    const response = await handler!({ url: APP_ENTRY });
    expect(response.status).toBe(200);
    expect(response.headers.get('content-security-policy')).toBe(cspFor('prod', 'header'));
    expect(await response.text()).toContain('<title>t</title>');
  });

  it('不存在的文件和越界请求都返回 404', async () => {
    expect((await handler!({ url: 'app://board/missing.js' })).status).toBe(404);
    expect((await handler!({ url: 'app://board/..%2f..%2fetc%2fhosts.json' })).status).toBe(404);
  });

  it('动态图片与冻结帧分别返回 immutable 和 no-store 缓存头', async () => {
    let dynamicHandler: ((request: { url: string }) => Promise<Response>) | undefined;
    registerAppProtocol(
      {
        handle: (_scheme, fn) => {
          dynamicHandler = fn as unknown as typeof dynamicHandler;
        },
      },
      dir,
      (pathname) => {
        if (pathname === '/files/abc.webp')
          return Promise.resolve({ bytes: Buffer.from('w'), mime: 'image/webp', immutable: true });
        if (pathname === '/capture-frame/1')
          return Promise.resolve({ bytes: Buffer.from('f'), mime: 'image/jpeg', immutable: false });
        return Promise.resolve(undefined);
      },
      'http://localhost:5173',
    );
    const fileRes = await dynamicHandler!({ url: 'app://board/files/abc.webp' });
    expect(fileRes.status).toBe(200);
    expect(fileRes.headers.get('cache-control')).toContain('immutable');
    expect(fileRes.headers.get('access-control-allow-origin')).toBe('http://localhost:5173');
    const frameRes = await dynamicHandler!({ url: 'app://board/capture-frame/1' });
    expect(frameRes.status).toBe(200);
    expect(frameRes.headers.get('cache-control')).toBe('no-store');
  });
});
