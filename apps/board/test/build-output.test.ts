import { existsSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { APP_ENTRY, resolveAppFile } from '../src/main/app-protocol';
import { cspFor } from '../src/main/csp';

const OUT = fileURLToPath(new URL('../out', import.meta.url));
const built = existsSync(join(OUT, 'renderer/index.html'));

describe.skipIf(!built)('打包产物', () => {
  const read = (file: string) => readFileSync(join(OUT, file), 'utf8');

  it('index.html 带正式的内容安全策略', () => {
    const html = read('renderer/index.html');
    expect(html).toContain(`<meta http-equiv="Content-Security-Policy" content="${cspFor('prod', 'meta')}" />`);
    expect(html).not.toContain('<!-- csp -->');
  });

  it('index.html 引用的每个文件都能经 app:// 读到，类型是脚本或样式', () => {
    const html = read('renderer/index.html');
    const refs = [...html.matchAll(/\b(?:src|href)="([^"]+)"/g)].map((match) => match[1]!);
    expect(refs.length).toBeGreaterThan(0);
    for (const ref of refs) {
      const file = resolveAppFile(join(OUT, 'renderer'), new URL(ref, APP_ENTRY).toString());
      expect(file, ref).toBeDefined();
      expect(existsSync(file!.path), ref).toBe(true);
      expect(file!.mime, ref).toMatch(/^text\/(javascript|css);/);
    }
  });

  it('没有内联脚本', () => {
    expect(read('renderer/index.html')).not.toMatch(/<script(?![^>]*\bsrc=)[^>]*>/);
  });

  it('预加载脚本是 CommonJS（沙箱里不能用 ESM 预加载）', () => {
    const preload = read('preload/index.js');
    expect(preload).toMatch(/require\(["']electron["']\)/);
    expect(preload).not.toMatch(/^\s*import[\s{]/m);
  });

  it('主进程把协议包打进去了（不在运行时找 TypeScript 源码）', () => {
    const main = read('main/index.js');
    expect(main).not.toContain('@aiclass/classroom-protocol');
    expect(main).toMatch(/require\(["']electron["']\)/);
  });

  it('公共渲染入口 chunk 体积不超性能预算（<= 550 KB）', () => {
    const html = read('renderer/index.html');
    const scripts = [...html.matchAll(/\bsrc="([^"]+\.js)"/g)].map((match) => match[1]!);
    expect(scripts.length).toBeGreaterThan(0);
    for (const ref of scripts) {
      const file = resolveAppFile(join(OUT, 'renderer'), new URL(ref, APP_ENTRY).toString());
      expect(file, ref).toBeDefined();
      expect(statSync(file!.path).size, `${ref} exceeded 550 KB entry budget`).toBeLessThanOrEqual(550 * 1024);
    }
  });
});
