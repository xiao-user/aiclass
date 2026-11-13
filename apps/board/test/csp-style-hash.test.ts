// 组件库的底层 React Aria 往页面里注入一条固定样式（touch-action），正式包靠它的 sha256 哈希放行（E 的 ADR-9）。
// 升级 react-aria 后样式文本一变，哈希就对不上，界面控制台会报"内容安全策略拦截"；
// 这里从 node_modules 里读出它实际注入的文本重算，让升级时当场红，不用等到端到端测试。
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { cspFor, REACT_ARIA_PRESS_STYLE_HASH } from '../src/main/csp';

const USE_PRESS = fileURLToPath(
  new URL('../node_modules/react-aria/dist/private/interactions/usePress.mjs', import.meta.url),
);

/** usePress 注入的样式文本（模板字符串里插入属性名，再 trim，和它运行时一致）。 */
function injectedStyle(source: string): string {
  const attribute = /const \S*PRESSABLE_ATTRIBUTE = '([^']+)'/.exec(source)?.[1];
  const template = /style\.textContent = `([\s\S]*?)`\.trim\(\)/.exec(source)?.[1];
  if (attribute === undefined || template === undefined) {
    throw new Error('react-aria 的 usePress 写法变了：重新找它注入的样式，更新 csp.ts 里的哈希（ADR-9）');
  }
  return template.replace(/\$\{[^}]*PRESSABLE_ATTRIBUTE\}/, attribute).trim();
}

const hashOf = (text: string): string => `'sha256-${createHash('sha256').update(text).digest('base64')}'`;

describe('React Aria 注入样式的哈希（ADR-9）', () => {
  it('和 node_modules 里实际注入的样式一致', () => {
    expect(REACT_ARIA_PRESS_STYLE_HASH).toBe(hashOf(injectedStyle(readFileSync(USE_PRESS, 'utf8'))));
  });

  it('找样式的写法抓得住变化（反例：样式文本变了，哈希就不同）', () => {
    const source = readFileSync(USE_PRESS, 'utf8');
    const changed = source.replace('touch-action: pan-x pan-y pinch-zoom;', 'touch-action: none;');
    expect(changed).not.toBe(source);
    expect(hashOf(injectedStyle(changed))).not.toBe(REACT_ARIA_PRESS_STYLE_HASH);
  });

  it('正式包的 style-src 只有 self 和这一个哈希（不加 unsafe-inline）', () => {
    for (const delivery of ['header', 'meta'] as const) {
      const sources = /style-src ([^;]+)/.exec(cspFor('prod', delivery))?.[1]?.split(' ');
      expect(sources).toEqual(["'self'", REACT_ARIA_PRESS_STYLE_HASH]);
    }
  });

  it('开发时 style-src 不带哈希（同时有哈希和 unsafe-inline，浏览器会忽略 unsafe-inline，Vite 注入的样式就被拦）', () => {
    const sources = /style-src ([^;]+)/.exec(cspFor('dev', 'meta'))?.[1]?.split(' ');
    expect(sources).toEqual(["'self'", "'unsafe-inline'"]);
  });
});
