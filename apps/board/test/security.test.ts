import type { Session, WebContents, WebFrameMain } from 'electron';
import { describe, expect, it, vi } from 'vitest';
import { cspFor } from '../src/main/csp';
import {
  NETWORK_URL_PATTERNS,
  SECURE_WEB_PREFERENCES,
  hardenWebContents,
  isAllowedUrl,
  isTrustedSender,
  lockDownSession,
  originOf,
  secureWindowOptions,
} from '../src/main/security';

const APP = 'app://board';
const DEV = 'http://localhost:5173';

type Listener = (event: { url?: string; preventDefault: () => void }) => void;

function fakeContents() {
  const listeners = new Map<string, Listener>();
  let openHandler: (() => unknown) | undefined;
  const contents = {
    setWindowOpenHandler(handler: () => unknown) {
      openHandler = handler;
    },
    on(name: string, listener: Listener) {
      listeners.set(name, listener);
      return contents;
    },
  };
  const fire = (name: string, url?: string) => {
    const preventDefault = vi.fn();
    listeners.get(name)?.({ ...(url === undefined ? {} : { url }), preventDefault });
    return preventDefault;
  };
  return { contents: contents as unknown as WebContents, fire, openWindow: () => openHandler?.() };
}

function fakeSession() {
  const calls: Record<string, unknown[]> = {};
  const record =
    (name: string) =>
    (...args: unknown[]) => {
      calls[name] = args;
    };
  const session = {
    setPermissionRequestHandler: record('permissionRequest'),
    setPermissionCheckHandler: record('permissionCheck'),
    setDevicePermissionHandler: record('devicePermission'),
    on: record('on'),
    webRequest: { onBeforeRequest: record('beforeRequest') },
  };
  return { session: session as unknown as Session, calls };
}

describe('窗口选项', () => {
  it('打开安全清单要求的每一项，开发者工具按参数开关', () => {
    const options = secureWindowOptions({ width: 800, height: 600 }, { preload: '/x/preload.js', devTools: false });
    expect(options.webPreferences).toEqual({ ...SECURE_WEB_PREFERENCES, preload: '/x/preload.js', devTools: false });
    expect(SECURE_WEB_PREFERENCES).toMatchObject({
      contextIsolation: true,
      sandbox: true,
      nodeIntegration: false,
      nodeIntegrationInWorker: false,
      nodeIntegrationInSubFrames: false,
      webSecurity: true,
      allowRunningInsecureContent: false,
      webviewTag: false,
    });
  });

  it('不许调用方自己传 webPreferences', () => {
    const sneaky = { webPreferences: { sandbox: false } } as unknown as Parameters<typeof secureWindowOptions>[0];
    expect(() => secureWindowOptions(sneaky, { preload: '', devTools: false })).toThrow();
  });
});

describe('来源判断', () => {
  it.each([
    ['app://board/index.html', true],
    ['app://board/assets/index.js', true],
    ['app://other/index.html', false],
    ['app://user@board/index.html', false],
    ['https://evil.example/', false],
    ['http://localhost:5173/', false],
    ['file:///C:/Windows/win.ini', false],
    ['javascript:alert(1)', false],
    ['data:text/html,<script>alert(1)</script>', false],
    ['不是网址', false],
  ])('%s → %s', (url, allowed) => {
    expect(isAllowedUrl(url, [APP])).toBe(allowed);
  });

  it('开发服务器只在开发时加进允许列表', () => {
    expect(isAllowedUrl(`${DEV}/src/main.tsx`, [APP, DEV])).toBe(true);
    expect(originOf(`${DEV}/x`)).toBe(DEV);
    expect(originOf('app://board/a/b.js')).toBe(APP);
  });
});

describe('IPC 发送方', () => {
  const top = { url: 'app://board/index.html', parent: null } as unknown as WebFrameMain;

  it('只认我们页面的顶层框架', () => {
    expect(isTrustedSender(top, [APP])).toBe(true);
    expect(isTrustedSender({ url: 'app://board/index.html', parent: top }, [APP])).toBe(false);
    expect(isTrustedSender({ url: 'https://evil.example/', parent: null }, [APP])).toBe(false);
    expect(isTrustedSender(null, [APP])).toBe(false);
    expect(isTrustedSender(undefined, [APP])).toBe(false);
  });
});

describe('页面加固', () => {
  it('不开新窗口', () => {
    const { contents, openWindow } = fakeContents();
    hardenWebContents(contents, [APP]);
    expect(openWindow()).toEqual({ action: 'deny' });
  });

  it.each(['will-navigate', 'will-redirect'])('%s：外部地址被拦下，自己的页面放行', (name) => {
    const { contents, fire } = fakeContents();
    hardenWebContents(contents, [APP]);
    expect(fire(name, 'https://evil.example/')).toHaveBeenCalled();
    expect(fire(name, 'file:///etc/passwd')).toHaveBeenCalled();
    expect(fire(name, 'app://board/index.html')).not.toHaveBeenCalled();
  });

  it('不许嵌 webview', () => {
    const { contents, fire } = fakeContents();
    hardenWebContents(contents, [APP]);
    expect(fire('will-attach-webview')).toHaveBeenCalled();
  });
});

describe('会话', () => {
  it('拒绝所有权限申请和设备访问', () => {
    const { session, calls } = fakeSession();
    lockDownSession(session, [APP]);
    const callback = vi.fn();
    const [requestHandler] = calls['permissionRequest'] as [(...args: unknown[]) => void];
    requestHandler({}, 'media', callback);
    expect(callback).toHaveBeenCalledWith(false);
    const [checkHandler] = calls['permissionCheck'] as [() => boolean];
    expect(checkHandler()).toBe(false);
    const [deviceHandler] = calls['devicePermission'] as [() => boolean];
    expect(deviceHandler()).toBe(false);
  });

  it('不下载文件', () => {
    const { session, calls } = fakeSession();
    lockDownSession(session, [APP]);
    const [name, listener] = calls['on'] as [string, (event: { preventDefault: () => void }) => void];
    const preventDefault = vi.fn();
    listener({ preventDefault });
    expect(name).toBe('will-download');
    expect(preventDefault).toHaveBeenCalled();
  });

  it('界面不联网；开发时只放行开发服务器', () => {
    for (const [allowed, url, cancel] of [
      [[APP], 'https://api.example/v1', true],
      [[APP], 'wss://relay.example/classroom', true],
      [[APP, DEV], `${DEV}/@vite/client`, false],
      [[APP, DEV], 'ws://localhost:5173/?token=dev', false],
      [[APP], 'ws://localhost:5173/', true],
      [[APP, DEV], 'ws://localhost:5174/', true],
      [[APP, DEV], 'ws://evil.example:5173/', true],
      [[APP, DEV], 'ws://user:pass@localhost:5173/', true],
      [[APP, DEV], 'https://cdn.example/react.js', true],
    ] as const) {
      const { session, calls } = fakeSession();
      lockDownSession(session, allowed);
      const [filter, handler] = calls['beforeRequest'] as [
        { urls: string[] },
        (details: { url: string }, callback: (response: { cancel: boolean }) => void) => void,
      ];
      expect(filter.urls).toEqual(NETWORK_URL_PATTERNS);
      const callback = vi.fn();
      handler({ url }, callback);
      expect(callback).toHaveBeenCalledWith({ cancel });
    }
  });
});

describe('内容安全策略', () => {
  it.each(['header', 'meta'] as const)('正式包（%s）：不放行内联脚本、eval 和任何外部来源', (delivery) => {
    const csp = cspFor('prod', delivery);
    for (const directive of ["default-src 'none'", "script-src 'self'", "object-src 'none'", "base-uri 'none'"]) {
      expect(csp).toContain(directive);
    }
    expect(csp).not.toMatch(/unsafe-inline|unsafe-eval|https?:|wss?:|\*/);
  });

  it('frame-ancestors 只放响应头（meta 里浏览器会忽略）', () => {
    expect(cspFor('prod', 'header')).toContain("frame-ancestors 'none'");
    expect(cspFor('prod', 'meta')).not.toContain('frame-ancestors');
  });

  it('开发时也不放行内联脚本和 eval', () => {
    const csp = cspFor('dev', 'meta');
    expect(csp).toMatch(/script-src 'self'(;|$)/);
    expect(csp).not.toContain('unsafe-eval');
  });
});
