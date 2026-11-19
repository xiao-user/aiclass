import { stripRemoteSources } from './font-sources';

declare global {
  interface Window {
    EXCALIDRAW_ASSET_PATH?: string | string[];
  }
}

window.EXCALIDRAW_ASSET_PATH = '/excalidraw-assets/';

const NativeFontFace = window.FontFace;
class LocalFontFace extends NativeFontFace {
  constructor(family: string, source: string | BufferSource, descriptors?: FontFaceDescriptors) {
    super(
      family,
      typeof source === 'string' ? stripRemoteSources(source, window.location.origin) : source,
      descriptors,
    );
  }
}
Object.defineProperty(window, 'FontFace', { value: LocalFontFace, configurable: true, writable: true });

export {};
