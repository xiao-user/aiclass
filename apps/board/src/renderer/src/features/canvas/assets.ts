// Excalidraw 的字体从哪里取：打包时由 electron.vite.config.ts 拷进 out/renderer/excalidraw-assets/，
// 走 app://board/ 本地加载。不设的话它会去 CDN 取，内容安全策略不放行，大屏也常常没网（ADR-4）。
// 由 CanvasBoard.tsx（主包）引入，保证在 Excalidraw 的块加载之前执行。
import { stripRemoteSources } from './font-sources';

declare global {
  interface Window {
    EXCALIDRAW_ASSET_PATH?: string | string[];
  }
}

window.EXCALIDRAW_ASSET_PATH = '/excalidraw-assets/';

// 它给每个字体再配一个 CDN 备用地址：构造 FontFace 时去掉（见 font-sources.ts）
const NativeFontFace = window.FontFace;
class LocalFontFace extends NativeFontFace {
  constructor(family: string, source: string | BufferSource, descriptors?: FontFaceDescriptors) {
    super(family, typeof source === 'string' ? stripRemoteSources(source) : source, descriptors);
  }
}
Object.defineProperty(window, 'FontFace', { value: LocalFontFace, configurable: true, writable: true });

export {};
