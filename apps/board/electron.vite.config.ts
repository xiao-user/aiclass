import { createReadStream, existsSync } from 'node:fs';
import { cp } from 'node:fs/promises';
import { join, normalize, resolve } from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'electron-vite';
import type { Plugin } from 'vite';
import { cspFor } from './src/main/csp';

const CSP_PLACEHOLDER = '<!-- csp -->';

/** 把内容安全策略写进 index.html：开发时用开发的策略，打包时用正式的。 */
function cspMeta(): Plugin {
  let mode: 'dev' | 'prod' = 'prod';
  return {
    name: 'aiclass-csp-meta',
    configResolved(config) {
      mode = config.command === 'serve' ? 'dev' : 'prod';
    },
    transformIndexHtml(html) {
      if (html.split(CSP_PLACEHOLDER).length !== 2) throw new Error(`index.html 里要有且只有一个 ${CSP_PLACEHOLDER}`);
      return html.replace(
        CSP_PLACEHOLDER,
        `<meta http-equiv="Content-Security-Policy" content="${cspFor(mode, 'meta')}" />`,
      );
    },
  };
}

const EXCALIDRAW_FONTS = resolve(import.meta.dirname, 'node_modules/@excalidraw/excalidraw/dist/prod/fonts');
const FONTS_ROUTE = '/excalidraw-assets/fonts';

/**
 * Excalidraw 的字体（含中文手写体，约 13 MB）随包带上，走 app://board/excalidraw-assets/ 本地加载
 * （见 src/renderer/src/features/canvas/assets.ts）。不提交进仓库：打包时从 node_modules 拷，开发时直接给。
 */
function excalidrawFonts(): Plugin {
  let outDir = '';
  return {
    name: 'aiclass-excalidraw-fonts',
    configResolved(config) {
      outDir = resolve(config.root, config.build.outDir);
    },
    async closeBundle() {
      if (outDir !== '') await cp(EXCALIDRAW_FONTS, join(outDir, FONTS_ROUTE), { recursive: true });
    },
    configureServer(server) {
      server.middlewares.use(FONTS_ROUTE, (request, response, next) => {
        const file = normalize(join(EXCALIDRAW_FONTS, decodeURIComponent((request.url ?? '').split('?')[0]!)));
        if (!file.startsWith(EXCALIDRAW_FONTS) || !file.endsWith('.woff2') || !existsSync(file)) {
          next();
          return;
        }
        response.setHeader('content-type', 'font/woff2');
        createReadStream(file).pipe(response);
      });
    },
  };
}

export default defineConfig({
  main: {},
  preload: {},
  renderer: {
    // Tailwind 4 把组件库 HeroUI 的样式编成静态 CSS 文件（ADR-9），运行时不往页面里写 <style>
    plugins: [tailwindcss(), cspMeta(), excalidrawFonts()],
    build: {
      rollupOptions: {
        onwarn(warning, warn) {
          // Excalidraw 依赖的 Radix 组件带 "use client"：只对 React 服务端组件有意义，打包进 Electron 时不用管
          if (warning.code === 'MODULE_LEVEL_DIRECTIVE') return;
          warn(warning);
        },
      },
    },
  },
});
