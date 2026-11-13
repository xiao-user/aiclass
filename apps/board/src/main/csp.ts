// 内容安全策略（Electron 安全清单第 7 条，A 的 P22）。
// 正式包：app:// 协议处理器的响应头 + index.html 里的 meta（两条都生效，取交集）。
// 开发：页面来自 Vite 开发服务器，只有 meta；样式由 Vite 注入成 <style>，热更新走 WebSocket，所以放宽这两项
// （开发时 style-src 不带哈希：同时有哈希和 'unsafe-inline' 时浏览器会忽略 'unsafe-inline'）。

export type CspMode = 'dev' | 'prod';
export type CspDelivery = 'header' | 'meta';

/**
 * React Aria（组件库 HeroUI 的底层）在页面里注入的一条固定样式（`usePress`：`touch-action`，88 个字符），
 * 这是正式包里唯一被 `style-src 'self'` 拦的东西。放行它靠样式文本的 sha256 哈希，不用 `unsafe-inline`（ADR-9）。
 * 哈希随 `react-aria` 的版本变：`test/csp-style-hash.test.ts` 从 node_modules 里读出实际文本重算并比对，升级后它先红。
 */
export const REACT_ARIA_PRESS_STYLE_HASH = "'sha256-38RhXrc7EdReTKsOm23ZPOCUgniTUUcjky8QOOrQx6o='";

const BASE: Readonly<Record<string, readonly string[]>> = {
  'default-src': ["'none'"],
  'script-src': ["'self'"],
  'style-src': ["'self'", REACT_ARIA_PRESS_STYLE_HASH],
  // data: / blob:：画布（Excalidraw）里的图片、公式和导出的投屏图都是 data URL / Blob
  'img-src': ["'self'", 'data:', 'blob:'],
  'font-src': ["'self'"],
  'connect-src': ["'none'"],
  'base-uri': ["'none'"],
  'form-action': ["'none'"],
  'object-src': ["'none'"],
};

export function cspFor(mode: CspMode, delivery: CspDelivery): string {
  const directives: Record<string, readonly string[]> = { ...BASE };
  if (mode === 'dev') {
    directives['style-src'] = ["'self'", "'unsafe-inline'"];
    directives['connect-src'] = ["'self'", 'ws://localhost:*'];
  }
  // frame-ancestors 写在 meta 里会被浏览器忽略并报警告，只放响应头。
  if (delivery === 'header') directives['frame-ancestors'] = ["'none'"];
  return Object.entries(directives)
    .map(([name, sources]) => `${name} ${sources.join(' ')}`)
    .join('; ');
}
