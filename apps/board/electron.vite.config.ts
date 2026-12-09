import { createReadStream, existsSync } from 'node:fs';
import { cp, mkdir } from 'node:fs/promises';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { join, normalize, resolve } from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'electron-vite';
import type { Plugin } from 'vite';
import { excalidrawExtraTools } from './scripts/excalidraw-extra-tools';
import { cspFor } from './src/main/csp';

const CSP_PLACEHOLDER = '<!-- csp -->';

function nativeScreenCapture(): Plugin {
  const source = resolve(import.meta.dirname, 'native/ScreenCapture.swift');
  return {
    name: 'aiclass-native-capture',
    buildStart() {
      this.addWatchFile(source);
    },
    async closeBundle() {
      if (process.platform !== 'darwin') return;
      const output = resolve(import.meta.dirname, 'out/native/screen-capture');
      await mkdir(resolve(output, '..'), { recursive: true });
      const run = promisify(execFile);
      await run('/usr/bin/xcrun', [
        'swiftc',
        '-O',
        '-parse-as-library',
        '-target',
        `${process.arch === 'arm64' ? 'arm64' : 'x86_64'}-apple-macos12.0`,
        source,
        '-o',
        output,
      ]);
      await run(output, ['--self-test']);
      await run('/usr/bin/codesign', ['--force', '--sign', '-', output]);
    },
  };
}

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
const RENDERER_SOURCE = resolve(import.meta.dirname, 'src/renderer/src');
const CENTRAL_ICONS_INSTALLED = existsSync(
  resolve(import.meta.dirname, 'node_modules/@central-icons-react/round-outlined-radius-3-stroke-2/package.json'),
);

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
  main: { plugins: [nativeScreenCapture()] },
  preload: {},
  renderer: {
    resolve: {
      alias: {
        '@/design/icons': resolve(
          RENDERER_SOURCE,
          CENTRAL_ICONS_INSTALLED ? 'design/icons.central.mjs' : 'design/icons.ts',
        ),
        '@': RENDERER_SOURCE,
      },
    },
    plugins: [
      tailwindcss(),
      cspMeta(),
      excalidrawFonts(),
      excalidrawExtraTools(resolve(import.meta.dirname, 'node_modules/@excalidraw/excalidraw/package.json')),
    ],
    optimizeDeps: {
      include: [
        'react',
        'react-dom',
        'react-dom/client',
        'react/jsx-runtime',
        'react/jsx-dev-runtime',
        'use-sync-external-store/shim/with-selector',
        'use-sync-external-store/shim',
        'use-sync-external-store/shim/with-selector.js',
        'use-sync-external-store/shim/index.js',
        '@dnd-kit/core',
        '@dnd-kit/sortable',
        '@dnd-kit/utilities',
      ],
    },
    build: {
      rollupOptions: {
        onwarn(warning, warn) {
          if (warning.code === 'MODULE_LEVEL_DIRECTIVE') return;
          warn(warning);
        },
      },
    },
  },
});
