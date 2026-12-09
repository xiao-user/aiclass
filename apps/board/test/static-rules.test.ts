import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';
import { describe, expect, it } from 'vitest';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

function walk(dir: string): string[] {
  return readdirSync(join(ROOT, dir), { withFileTypes: true }).flatMap((entry) => {
    const path = `${dir}/${entry.name}`;
    return entry.isDirectory() ? walk(path) : [path];
  });
}

const sources = walk('src')
  .filter((file) => /\.(ts|tsx|mjs|html|css)$/.test(file))
  .map((file) => ({ file, lines: readFileSync(join(ROOT, file), 'utf8').split('\n') }));

interface Rule {
  readonly name: string;
  readonly files: (file: string) => boolean;
  readonly pattern: RegExp;
  readonly allowed?: (file: string, line: string) => boolean;
  readonly bad: string;
}

const all = () => true;
const under = (prefix: string) => (file: string) => file.startsWith(prefix);

function unguardedWindows(file: string, text: string): number[] {
  const source = ts.createSourceFile(file, text, ts.ScriptTarget.Latest, true);
  const violations: number[] = [];
  function visit(node: ts.Node): void {
    if (ts.isNewExpression(node) && ts.isIdentifier(node.expression) && node.expression.text === 'BrowserWindow') {
      const options = node.arguments?.[0];
      if (!options || !ts.isCallExpression(options) || options.expression.getText(source) !== 'secureWindowOptions') {
        violations.push(source.getLineAndCharacterOfPosition(node.getStart(source)).line + 1);
      }
    }
    ts.forEachChild(node, visit);
  }
  visit(source);
  return violations;
}

const RULES: readonly Rule[] = [
  {
    name: 'webPreferences 只在 security.ts 里设置',
    files: (file) => file !== 'src/main/security.ts',
    pattern: /webPreferences/,
    bad: 'new BrowserWindow({ webPreferences: { preload } })',
  },
  {
    name: '不许关掉安全选项',
    files: all,
    pattern:
      /\b(nodeIntegration\w*|allowRunningInsecureContent|webviewTag|experimentalFeatures|bypassCSP)\s*:\s*true|\b(contextIsolation|sandbox|webSecurity)\s*:\s*false/,
    bad: '{ sandbox: false }',
  },
  {
    name: '不用 remote 模块',
    files: all,
    pattern: /@electron\/remote|enableRemoteModule/,
    bad: "import remote from '@electron/remote';",
  },
  {
    name: 'IPC 只经 handleTrusted 注册',
    files: (file) => file !== 'src/main/ipc.ts',
    pattern: /ipcMain\.(handle|handleOnce|on|once|addListener)\(/,
    bad: "ipcMain.handle('x', () => 1);",
  },
  {
    name: '仅允许直接打开 macOS 的屏幕录制设置',
    files: all,
    pattern: /\bopenExternal\s*\(/,
    bad: 'shell.openExternal(url);',
    allowed: (file, line) =>
      file === 'src/main/board/controller.ts' &&
      line.trim() ===
        "await shell.openExternal('x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture');",
  },
  {
    name: '不往页面里注入代码',
    files: all,
    pattern: /executeJavaScript\(|insertCSS\(/,
    bad: "win.webContents.executeJavaScript('1');",
  },
  {
    name: '主进程不加载外部网址',
    files: under('src/main/'),
    pattern: /loadURL\(\s*['"`]https?:/,
    bad: "win.loadURL('https://example.com');",
  },
  {
    name: '界面不用 innerHTML、eval',
    files: under('src/renderer/'),
    pattern: /dangerouslySetInnerHTML|\.innerHTML\s*=|\beval\(|new Function\(/,
    bad: '<div dangerouslySetInnerHTML={{ __html: html }} />',
  },
  {
    name: '预加载只用 invoke 和包好的订阅，不把 ipcRenderer 交给页面',
    files: under('src/preload/'),
    pattern:
      /ipcRenderer\.(send|sendSync|once|addListener|postMessage)\(|ipcRenderer\.on\((?!channel, wrapped\))|exposeInMainWorld\([^)]*\bipcRenderer\b/,
    bad: "ipcRenderer.on('anything', (event, value) => callback(event));",
  },
  {
    name: '订阅只认 IPC_EVENTS 里列出的通道',
    files: under('src/preload/'),
    pattern: /(?<!function )subscribe<[^>]+>\((?!IPC_EVENTS\.)/,
    bad: "subscribe<string>('board:secret', listener)",
  },
  {
    name: '预加载只引入 electron 和 shared',
    files: under('src/preload/'),
    pattern: /from\s+['"](?!electron['"])(?!\.\.\/shared\/)[^'"]+['"]/,
    bad: "import { readFileSync } from 'node:fs';",
  },
  {
    name: '页面不引用外部网址',
    files: (file) => file.endsWith('.html'),
    pattern: /(src|href)\s*=\s*["']?(https?:)?\/\//,
    bad: '<script src="https://cdn.example/x.js"></script>',
  },
  {
    name: '页面没有内联脚本',
    files: (file) => file.endsWith('.html'),
    pattern: /<script(?![^>]*\bsrc=)[^>]*>/,
    bad: '<script>alert(1)</script>',
  },
  {
    name: '源码中不硬编码公网 IPv4 地址（改用域名或环境变量）',
    files: all,
    pattern:
      /https?:\/\/(?!127\.0\.0\.1\b|0\.0\.0\.0\b|10\.\d+\.\d+\.\d+\b|192\.168\.\d+\.\d+\b)\d{1,3}(?:\.\d{1,3}){3}/,
    bad: "const origin = 'https://134.175.143.14';",
  },
];

function violations(rule: Rule): string[] {
  return sources
    .filter(({ file }) => rule.files(file))
    .flatMap(({ file, lines }) =>
      lines.flatMap((line, index) =>
        rule.pattern.test(line) && !rule.allowed?.(file, line) ? [`${file}:${index + 1}: ${line.trim()}`] : [],
      ),
    );
}

describe('Electron 安全规则', () => {
  it('窗口构造参数必须通过 secureWindowOptions，跨行写法也检查', () => {
    expect(unguardedWindows('fixture.ts', 'new BrowserWindow(\n  { width: 800 },\n);')).toEqual([1]);
    expect(unguardedWindows('fixture.ts', 'new BrowserWindow(\n  secureWindowOptions(options, page),\n);')).toEqual([]);
    expect(
      sources
        .filter(({ file }) => /\.tsx?$/.test(file))
        .flatMap(({ file, lines }) => unguardedWindows(file, lines.join('\n')).map((line) => `${file}:${line}`)),
    ).toEqual([]);
  });

  it('扫到了源码', () => {
    expect(sources.map(({ file }) => file)).toEqual(
      expect.arrayContaining(['src/main/index.ts', 'src/preload/index.ts', 'src/renderer/index.html']),
    );
  });

  for (const rule of RULES) {
    it(rule.name, () => {
      expect(rule.pattern.test(rule.bad), '规则抓不住它自己的反例').toBe(true);
      expect(violations(rule)).toEqual([]);
    });
  }

  it('主进程开了全局沙箱、登记了 app:// 协议、加固了每个页面和默认会话', () => {
    const main = readFileSync(join(ROOT, 'src/main/index.ts'), 'utf8');
    expect(main).toContain('app.enableSandbox()');
    expect(main).toContain('protocol.registerSchemesAsPrivileged([APP_SCHEME_PRIVILEGES])');
    expect(main).toMatch(/'web-contents-created',[^\n]*hardenWebContents\(/);
    expect(main).toContain('lockDownSession(session.defaultSession');
    expect(main).toMatch(/app\.isPackaged \? undefined : process\.env\['ELECTRON_RENDERER_URL'\]/);
  });

  it('index.html 留了一个内容安全策略的位置', () => {
    const html = readFileSync(join(ROOT, 'src/renderer/index.html'), 'utf8');
    expect(html.split('<!-- csp -->')).toHaveLength(2);
  });
});

const inPages = (file: string) => /^src\/renderer\/src\/(app|features|toolbar)\//.test(file);

const OWN_CONTROLS = ['src/renderer/src/features/lesson/StudentGrid.tsx'];

const CONTENT_COLORS = [
  'src/renderer/src/design/qr.tsx',
  'src/renderer/src/features/canvas/ExcalidrawHost.tsx',
  'src/renderer/src/features/view/StudentWork.tsx',
];

const UI_RULES: readonly Rule[] = [
  {
    name: '页面图标统一从 design/icons 引入',
    files: (file) =>
      file.startsWith('src/renderer/src/') &&
      !file.startsWith('src/renderer/src/components/ui/') &&
      file !== 'src/renderer/src/design/icons.ts' &&
      file !== 'src/renderer/src/design/icons.central.mjs',
    pattern: /['"](?:lucide-react(?:\/[^'"]+)?|@central-icons-react\/[^'"]+)['"]/,
    bad: "import { Plus } from 'lucide-react';",
  },
  {
    name: '页面里不自己写按钮、输入框、弹层（用组件库的）',
    files: (file) => inPages(file) && !OWN_CONTROLS.includes(file),
    pattern: /<(button|input|textarea|select|dialog)\b/,
    bad: '<button onClick={save}>保存</button>',
  },
  {
    name: '界面不写色值（颜色用组件库的变量）',
    files: (file) =>
      /^src\/renderer\/src\/.*\.(css|tsx)$/.test(file) &&
      !CONTENT_COLORS.includes(file) &&
      file !== 'src/renderer/src/design/theme.css' &&
      !file.startsWith('src/renderer/src/components/ui/'),
    pattern: /#[0-9a-fA-F]{3,8}\b|\b(rgb|rgba|hsl|hsla|oklch|oklab)\(/,
    bad: '.tile { color: #fff; }',
  },
  {
    name: '不用 overflow-x: hidden 掩盖横向溢出',
    files: (file) => /^src\/renderer\/src\/.*\.css$/.test(file),
    pattern: /\boverflow-x\s*:\s*hidden\b/,
    bad: '.panel { overflow-x: hidden; }',
  },
  {
    name: '不覆盖根 html 字号（尺寸统一走 --mm 标定）',
    files: (file) => /^src\/renderer\/src\/.*\.css$/.test(file),
    pattern: /(?:^|[},])\s*(?:html|:root)\s*\{[^}]*\bfont-size\s*:/,
    bad: 'html { font-size: 14px; }',
  },
];

describe('界面约定', () => {
  it('授权与备用图标入口提供相同的导出', () => {
    const exports = (file: string) => {
      const text = readFileSync(join(ROOT, 'src/renderer/src/design', file), 'utf8');
      return [...text.matchAll(/\b(Icon\w+)\s*(?=[,}])/g)].map(([, name]) => name).sort();
    };
    const fallback = exports('icons.ts');
    expect(fallback.length).toBeGreaterThan(0);
    expect(exports('icons.central.mjs')).toEqual(fallback);
  });

  for (const rule of UI_RULES) {
    it(rule.name, () => {
      expect(rule.pattern.test(rule.bad), '规则抓不住它自己的反例').toBe(true);
      expect(violations(rule)).toEqual([]);
    });
  }

  it('例外名单里的文件都还在（不留过期的例外）', () => {
    const present = new Set(sources.map(({ file }) => file));
    for (const file of [...OWN_CONTROLS, ...CONTENT_COLORS]) expect(present.has(file), file).toBe(true);
  });
});
