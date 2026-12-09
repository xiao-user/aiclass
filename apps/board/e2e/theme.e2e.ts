import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { type Page } from 'playwright-core';
import { launchBoard } from './launch-board';

const sleep = (ms: number) => new Promise((done) => setTimeout(done, ms));
const key = 'aiclass.theme.v1';

async function main(): Promise<void> {
  const root = mkdtempSync(join(tmpdir(), 'aiclass-theme-'));
  const output = resolve(process.argv[2] ?? '/tmp/aiclass-theme');
  mkdirSync(output, { recursive: true });
  const launch = () =>
    launchBoard({
      args: ['.', `--user-data-dir=${join(root, 'browser')}`],
      cwd: resolve(import.meta.dirname, '..'),
      env: {
        ...process.env,
        AICLASS_HEADLESS: '1',
        AICLASS_DATA_DIR: join(root, 'hub'),
        AICLASS_HUB_HOST: '127.0.0.1',
        AICLASS_HUB_PORT: '0',
      },
    });
  let app = await launch();
  const errors: string[] = [];
  const observe = (page: Page) => {
    page.on('pageerror', (error) => errors.push(String(error)));
    page.on('console', (message) => {
      if (message.type() === 'error') errors.push(message.text());
    });
  };
  app.on('window', observe);
  app.windows().forEach(observe);
  const pageFor = async (kind: string): Promise<Page> => {
    for (let attempt = 0; attempt < 150; attempt++) {
      const page = app
        .windows()
        .find((page) =>
          kind ? page.url().endsWith(`#${kind}`) : page.url().includes('?mm=') && !page.url().includes('#'),
        );
      if (page) {
        await page.waitForFunction(() => window.board !== undefined);
        return page;
      }
      await sleep(50);
    }
    throw new Error(`Missing ${kind} window`);
  };
  const expectTheme = async (page: Page, mode: string, resolved: string) => {
    await page.waitForFunction(
      ({ mode, resolved }) =>
        document.documentElement.dataset['themeMode'] === mode &&
        document.documentElement.classList.contains(resolved) &&
        getComputedStyle(document.documentElement).colorScheme === resolved,
      { mode, resolved },
    );
  };
  const nativeBackgrounds = () =>
    app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .filter((window) => !window.isDestroyed())
        .map((window) => ({
          url: window.webContents.getURL(),
          color: window.getBackgroundColor().toLowerCase(),
        })),
    );
  const evidence: unknown[] = [];
  try {
    let classroom = await pageFor('');
    await classroom.emulateMedia({ colorScheme: 'dark' });
    await expectTheme(classroom, 'system', 'dark');
    await classroom.emulateMedia({ colorScheme: 'light' });
    await expectTheme(classroom, 'system', 'light');
    for (const kind of ['quiz', 'interactive', 'timer'] as const)
      await classroom.evaluate((kind) => window.board.command({ c: 'window.open', kind }), kind);
    const toolbar = await pageFor('toolbar');
    const practice = await pageFor('quiz');
    const interactive = await pageFor('interactive');
    const timer = await pageFor('timer');
    await timer.getByRole('radio', { name: '2 分钟', exact: true }).click();
    await timer.getByRole('button', { name: '开始计时', exact: true }).click();
    const before = await timer.evaluate(() => window.board.getView());

    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    const panel = await pageFor('toolbar-panel');
    const windows = [classroom, toolbar, practice, interactive, timer, panel];
    for (const mode of ['dark', 'light'] as const) {
      await panel.getByRole('radio', { name: mode === 'dark' ? '深色' : '浅色', exact: true }).click();
      for (const page of windows) await expectTheme(page, mode, mode);
      const expectedBackground = mode === 'dark' ? '#0f141e' : '#eef2f8';
      for (let attempt = 0; attempt < 120; attempt++) {
        const backgrounds = await nativeBackgrounds();
        if (backgrounds.every((background) => background.color === expectedBackground)) break;
        if (attempt === 119)
          throw new Error(
            `Native ${mode} backgrounds did not follow the renderer theme: ${JSON.stringify(backgrounds)}`,
          );
        await sleep(50);
      }
      for (const page of windows)
        await page.waitForFunction(() =>
          document
            .getAnimations()
            .every(
              (animation) =>
                animation.playState !== 'running' || animation.effect?.getComputedTiming().iterations === Infinity,
            ),
        );
      const metrics = await panel.evaluate(() => {
        const style = getComputedStyle(document.documentElement);
        const canvas = document.createElement('canvas');
        canvas.width = canvas.height = 1;
        const context = canvas.getContext('2d')!;
        const pairs = [
          ['background', 'foreground'],
          ['card', 'foreground'],
          ['card', 'muted-foreground'],
          ['primary', 'primary-foreground'],
          ['primary-hover', 'primary-foreground'],
          ['primary-panel-end', 'primary-foreground'],
          ['primary-soft', 'primary-text'],
          ['card', 'success'],
          ['card', 'warning'],
          ['card', 'destructive'],
        ];
        const luminances = new Map(
          [...new Set(pairs.flat())].map((name) => {
            context.fillStyle = style.getPropertyValue(`--${name}`);
            context.fillRect(0, 0, 1, 1);
            const [r, g, b] = context.getImageData(0, 0, 1, 1).data;
            const channels = [r!, g!, b!].map((value) => {
              const channel = value / 255;
              return channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4;
            });
            return [name, channels[0]! * 0.2126 + channels[1]! * 0.7152 + channels[2]! * 0.0722] as const;
          }),
        );
        const chartStep = document.documentElement.classList.contains('dark') ? 11 : 9;
        const aliases = [
          ['foreground', 'gray-12'],
          ['card', 'gray-2'],
          ['primary', 'indigo-9'],
          ['chart-2', `green-${chartStep}`],
          ['chart-3', `amber-${chartStep}`],
          ['destructive', 'red-11'],
          ['backdrop', 'black-a7'],
        ];
        return {
          contrast: Object.fromEntries(
            pairs.map(([text, surface]) => {
              const a = luminances.get(text!)!;
              const b = luminances.get(surface!)!;
              return [`${text}/${surface}`, (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)];
            }),
          ),
          aliasesMatch: aliases.every(
            ([alias, source]) =>
              style.getPropertyValue(`--${alias}`).trim() === style.getPropertyValue(`--${source}`).trim(),
          ),
          tokens: Object.fromEntries(
            [
              'spacing',
              'gap',
              'gap-l',
              'radius',
              'radius-sm',
              'radius-md',
              'radius-lg',
              'radius-xl',
              'shadow-2xs',
              'shadow-xs',
              'shadow-sm',
              'shadow-md',
              'shadow-lg',
              'shadow-xl',
              'shadow-2xl',
              'gray-1',
              'sidebar',
              'sidebar-foreground',
              'chart-1',
              'chart-2',
              'chart-3',
              'chart-4',
              'chart-5',
            ].map((name) => [name, style.getPropertyValue(`--${name}`).trim()]),
          ),
          control: getComputedStyle(document.querySelector('[data-slot="toggle-group-item"][data-state="on"]')!)
            .backgroundColor,
          overflow: document.documentElement.scrollWidth > innerWidth,
        };
      });
      if (Object.values(metrics.contrast).some((value) => value < 4.5))
        throw new Error(`Low ${mode} contrast: ${JSON.stringify(metrics)}`);
      if (!metrics.aliasesMatch || Object.values(metrics.tokens).some((value) => !value) || metrics.overflow)
        throw new Error(`Incomplete ${mode} tokens or overflow: ${JSON.stringify(metrics)}`);
      evidence.push({ mode, ...metrics });
      await panel.screenshot({ path: join(output, `more-${mode}.png`) });
      await toolbar.screenshot({ path: join(output, `toolbar-${mode}.png`) });
      await practice.screenshot({ path: join(output, `prepared-${mode}.png`) });
      const after = await timer.evaluate(() => window.board.getView());
      if (after.timer?.endsAt !== before.timer?.endsAt || after.lesson?.lessonId !== before.lesson?.lessonId)
        throw new Error('Changing appearance reset timer or lesson');
    }

    await classroom.emulateMedia({ colorScheme: 'dark' });
    await expectTheme(classroom, 'light', 'light');
    await classroom.evaluate(() => window.board.command({ c: 'window.open', kind: 'canvas' }));
    const canvas = await pageFor('canvas');
    await expectTheme(canvas, 'light', 'light');
    await canvas.locator('.excalidraw').waitFor();
    await canvas.screenshot({ path: join(output, 'canvas-light.png') });
    await panel.getByRole('radio', { name: '深色', exact: true }).click();
    await expectTheme(canvas, 'dark', 'dark');
    await canvas.locator('.excalidraw.theme--dark').waitFor();
    await canvas.screenshot({ path: join(output, 'canvas-dark.png') });

    await panel.getByRole('radio', { name: '跟随系统', exact: true }).click();
    await expectTheme(classroom, 'system', 'dark');
    await classroom.emulateMedia({ colorScheme: 'light' });
    await expectTheme(classroom, 'system', 'light');
    await panel.getByRole('radio', { name: '浅色', exact: true }).click();
    await practice.reload();
    await expectTheme(practice, 'light', 'light');

    await app.close();
    app = await launch();
    app.on('window', observe);
    app.windows().forEach(observe);
    classroom = await pageFor('');
    await expectTheme(classroom, 'light', 'light');
    await classroom.evaluate((key) => localStorage.setItem(key, 'invalid'), key);
    await classroom.reload();
    await classroom.emulateMedia({ colorScheme: 'dark' });
    await expectTheme(classroom, 'system', 'dark');
    await classroom.evaluate(() => localStorage.clear());
    const restoredToolbar = await pageFor('toolbar');
    await restoredToolbar.emulateMedia({ colorScheme: 'light' });
    await expectTheme(restoredToolbar, 'system', 'light');
    if (errors.length) throw new Error(errors.join('\n'));
    writeFileSync(join(output, 'tokens-and-contrast.json'), JSON.stringify(evidence, null, 2));
    console.log(
      'Theme defaults, OS changes, manual priority, cross-window sync, canvas, reload/restart, invalid storage and contrast: passed',
    );
  } finally {
    await app.close();
    rmSync(root, { recursive: true, force: true });
  }
}

void main().catch((error: unknown) => {
  console.error(error);
  process.exitCode = 1;
});
