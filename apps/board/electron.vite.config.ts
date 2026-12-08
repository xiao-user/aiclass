import { createReadStream, existsSync, statSync } from 'node:fs';
import { cp, mkdir } from 'node:fs/promises';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { extname, join, normalize, resolve } from 'node:path';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'electron-vite';
import { build as viteBuild, type Plugin } from 'vite';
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

const QUIZ_DEMO_ROOT = resolve(import.meta.dirname, 'quiz-demo');
const QUIZ_DEMO_ROUTE = '/quiz-demo';
const QUIZ_DEMO_MIME: Readonly<Record<string, string>> = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.webp': 'image/webp',
  '.woff2': 'font/woff2',
};
const QUIZ_DEMO_BRIDGE = `window.addEventListener('classroom:window-action', (event) => {
  const action = event?.detail?.action;
  if (action === 'close' || action === 'min') {
    event.preventDefault();
    void window.board?.command({ c: 'window.hide' });
  }
});
`;

async function buildQuizDemo(outDir: string, mode: 'dev' | 'prod'): Promise<void> {
  if (!existsSync(resolve(QUIZ_DEMO_ROOT, 'index.html'))) return;
  const bridgeFile = 'host-bridge.js';
  const htmlPlugin: Plugin = {
    name: 'aiclass-quiz-demo-html',
    generateBundle() {
      this.emitFile({ type: 'asset', fileName: bridgeFile, source: QUIZ_DEMO_BRIDGE });
    },
    transformIndexHtml(html) {
      const cleaned = html
        .replace('<!-- figma:lang -->', 'zh-CN')
        .replace('<!-- figma:title -->', '随堂测练 & 互动答题')
        .replace('<!-- figma:head-start -->', '')
        .replace(
          '<!-- figma:head-end -->',
          `<meta http-equiv="Content-Security-Policy" content="${cspFor(mode, 'meta')}" />`,
        )
        .replace('<!-- figma:body-start -->', '')
        .replace('<!-- figma:body-end -->', `<script type="module" src="${QUIZ_DEMO_ROUTE}/${bridgeFile}"></script>`);
      return cleaned;
    },
  };
  await viteBuild({
    configFile: false,
    root: QUIZ_DEMO_ROOT,
    base: `${QUIZ_DEMO_ROUTE}/`,
    plugins: [tailwindcss(), htmlPlugin],
    resolve: {
      alias: {
        '@': resolve(QUIZ_DEMO_ROOT, 'src'),
      },
    },
    build: {
      outDir,
      emptyOutDir: true,
      reportCompressedSize: false,
      rollupOptions: {
        onwarn(warning, warn) {
          if (warning.code === 'MODULE_LEVEL_DIRECTIVE') return;
          warn(warning);
        },
      },
    },
    logLevel: 'warn',
  });
}

function quizDemoSubApp(): Plugin {
  let outDir = '';
  let devBuild: Promise<void> | undefined;
  return {
    name: 'aiclass-quiz-demo',
    configResolved(config) {
      outDir = resolve(config.root, config.build.outDir);
    },
    async closeBundle() {
      if (outDir !== '') await buildQuizDemo(join(outDir, 'quiz-demo'), 'prod');
    },
    configureServer(server) {
      const devOutDir = resolve(import.meta.dirname, 'out/renderer/quiz-demo');
      devBuild = buildQuizDemo(devOutDir, 'dev');
      server.middlewares.use(QUIZ_DEMO_ROUTE, (request, response, next) => {
        void (async () => {
          try {
            await devBuild;
            const rawPath = decodeURIComponent((request.url ?? '/').split('?')[0] || '/');
            const relative = rawPath.replace(/^\/+/, '') || 'index.html';
            const file = normalize(join(devOutDir, relative));
            if (!file.startsWith(devOutDir) || !existsSync(file) || !statSync(file).isFile()) {
              next();
              return;
            }
            const mime = QUIZ_DEMO_MIME[extname(file).toLowerCase()];
            if (!mime) {
              next();
              return;
            }
            response.setHeader('content-type', mime);
            createReadStream(file).pipe(response);
          } catch (error) {
            next(error);
          }
        })();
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
      quizDemoSubApp(),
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
