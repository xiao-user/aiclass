import { describe, expect, it } from 'vitest';
import { cspFor, UI_STYLE_HASHES } from '../src/main/csp';
import { uiStyleHashes } from '../scripts/ui-style-hashes.mts';

describe('shadcn底层固定样式授权', () => {
  it('Sonner和Radix滚动锁与实际安装版本一致', () => {
    expect([...UI_STYLE_HASHES]).toEqual(uiStyleHashes());
  });
  it('正式包仅允许self与已审查哈希，不加unsafe-inline', () => {
    for (const delivery of ['header', 'meta'] as const)
      expect(/style-src ([^;]+)/.exec(cspFor('prod', delivery))?.[1]?.split(' ')).toEqual([
        "'self'",
        ...UI_STYLE_HASHES,
      ]);
  });
  it('开发CSS热更新沿用开发策略', () => {
    expect(/style-src ([^;]+)/.exec(cspFor('dev', 'meta'))?.[1]?.split(' ')).toEqual(["'self'", "'unsafe-inline'"]);
  });
});
