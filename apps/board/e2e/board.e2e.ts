import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { type ElectronApplication, type Page } from 'playwright-core';
import { launchBoard } from './launch-board';
import type { BrowserWindow } from 'electron';
import type { BoardView } from '../src/shared/board-view';
import type { ExerciseArchive } from '../src/main/gateway/exercise-archive';

const boardDir = resolve(import.meta.dirname, '..');
const dartDir = resolve(boardDir, '../../packages/classroom-protocol/dart');
const shots = resolve(process.argv[2] ?? join(tmpdir(), 'aiclass-e2e-shots'));
const STUDENTS = 6;

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function waitView(page: Page, predicate: (view: BoardView) => boolean, timeoutMs = 20_000): Promise<BoardView> {
  const deadline = Date.now() + timeoutMs;
  for (;;) {
    const view = await page.evaluate(() => window.board.getView());
    if (predicate(view)) return view;
    if (Date.now() > deadline) throw new Error(`timeout; last view: ${JSON.stringify(view).slice(0, 400)}`);
    await sleep(150);
  }
}

async function toolWindow(
  app: ElectronApplication,
  kind: 'canvas' | 'practice' | 'timer' | 'toolbar-panel',
): Promise<Page> {
  for (let i = 0; i < 100; i++) {
    const page = app.windows().find((candidate) => candidate.url().endsWith(`#${kind}`));
    if (page !== undefined) {
      await page.waitForLoadState('domcontentloaded');
      return page;
    }
    await sleep(100);
  }
  throw new Error(`${kind} window not found`);
}

async function shot(page: Page, name: string): Promise<void> {
  await sleep(250);
  await page.screenshot({ path: join(shots, `${name}.png`) });
  console.log(`shot ${name}`);
}

async function assertWindowActions(page: Page): Promise<void> {
  const geometry = await page.locator('.window-controls, .canvas-window-controls').evaluate((controls) => {
    const hide = controls.querySelector('[aria-label="收起"]')!.getBoundingClientRect();
    const group = controls.getBoundingClientRect();
    return {
      right: hide.x + hide.width / 2 > innerWidth * 0.75,
      last: Math.abs(hide.right - group.right) <= 1,
      visible: hide.x >= 0 && hide.right <= innerWidth && hide.y >= innerHeight / 2 && hide.bottom <= innerHeight,
    };
  });
  if (!geometry.right || !geometry.last || !geometry.visible)
    throw new Error(`Window actions are not at the bottom right: ${JSON.stringify(geometry)}`);
}

async function assertTeachingFrame(page: Page): Promise<void> {
  const layout = await page.locator('.app').evaluate((app) => {
    const header = app.querySelector('.topbar, .prepared-browser')!.getBoundingClientRect();
    const footer = app.querySelector('footer')!;
    const controls = footer.querySelector('[aria-label="收起"]')!.getBoundingClientRect();
    const mm = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--mm'));
    const footerBox = footer.getBoundingClientRect();
    return {
      insets: [header.left, header.top, innerWidth - controls.right, innerHeight - controls.bottom],
      draggableFooter:
        getComputedStyle(footer).getPropertyValue('-webkit-app-region') === 'drag' &&
        Math.abs(footerBox.left) < 1 &&
        Math.abs(footerBox.right - innerWidth) < 1 &&
        Math.abs(footerBox.bottom - innerHeight) < 1,
      clickableFooter: [...footer.querySelectorAll('button')].every(
        (button) => getComputedStyle(button).getPropertyValue('-webkit-app-region') === 'no-drag',
      ),
      buttons: [...app.querySelectorAll('footer button')].map((button) => ({
        size: button.getAttribute('data-size'),
        height: button.getBoundingClientRect().height,
      })),
      mm,
    };
  });
  if (
    !layout.draggableFooter ||
    !layout.clickableFooter ||
    layout.insets.some((inset) => Math.abs(inset - layout.insets[0]!) > 1) ||
    layout.buttons.some((button) => button.size !== 'lg' || Math.abs(button.height - 36 * layout.mm) > 1)
  )
    throw new Error(`Window insets, button heights or footer drag regions differ: ${JSON.stringify(layout)}`);
}

async function canvasTool(page: Page, name: string): Promise<void> {
  await page.locator('.App-toolbar__extra-tools-trigger').click();
  await page.locator('.App-toolbar__extra-tools-dropdown').getByRole('button', { name, exact: true }).click();
  await page.locator('.App-toolbar__extra-tools-dropdown').waitFor({ state: 'hidden' });
}

async function checkToolbarDragRegion(page: Page): Promise<void> {
  const region = await page.evaluate(() => {
    const shell = document.querySelector('.toolbar-shell')!;
    const shellBox = shell.getBoundingClientRect();
    return {
      shell: getComputedStyle(shell).getPropertyValue('-webkit-app-region'),
      shadow: getComputedStyle(shell).boxShadow,
      outline: getComputedStyle(shell).outlineStyle,
      windowInsets: [shellBox.x, shellBox.y, innerWidth - shellBox.right, innerHeight - shellBox.bottom],
      unbalancedRows: [...document.querySelectorAll('.toolbar-slot:not([aria-hidden="true"]) button')].some(
        (button) => {
          const { top, bottom } = button.getBoundingClientRect();
          return top < 0 || bottom > innerHeight || Math.abs(top - (innerHeight - bottom)) > 1;
        },
      ),
      grips: [...document.querySelectorAll('.toolbar-drag')].map((handle) => {
        const grip = handle.getBoundingClientRect();
        return {
          region: getComputedStyle(handle).getPropertyValue('-webkit-app-region'),
          visible:
            grip.width > 0 &&
            grip.height > 0 &&
            grip.x >= 0 &&
            grip.right <= innerWidth &&
            document.elementFromPoint(grip.x + grip.width / 2, grip.y + grip.height / 2) === handle,
          excluded: [...document.querySelectorAll('.toolbar *')]
            .filter((element) => getComputedStyle(element).getPropertyValue('-webkit-app-region') === 'no-drag')
            .some((element) => {
              const rect = element.getBoundingClientRect();
              return rect.x < grip.right && rect.right > grip.x && rect.y < grip.bottom && rect.bottom > grip.y;
            }),
        };
      }),
      buttons: [...document.querySelectorAll('.toolbar-slot:not([aria-hidden="true"]) button')].map((button) =>
        getComputedStyle(button).getPropertyValue('-webkit-app-region'),
      ),
      hiddenRegions: [...document.querySelectorAll('.toolbar-slot[aria-hidden="true"] *')].map((element) =>
        getComputedStyle(element).getPropertyValue('-webkit-app-region'),
      ),
    };
  });
  if (
    region.shell !== 'drag' ||
    region.shadow !== 'none' ||
    region.outline !== 'none' ||
    region.unbalancedRows ||
    region.windowInsets.some((space) => Math.abs(space) > 1) ||
    region.grips.length !== 2 ||
    region.grips.some((grip) => grip.region !== 'drag' || !grip.visible || grip.excluded) ||
    region.buttons.some((value) => value !== 'no-drag') ||
    region.hiddenRegions.some((value) => value !== 'none')
  )
    throw new Error(`toolbar native drag region is missing or blocked: ${JSON.stringify(region)}`);
}

function toolbarTransitionFrames(page: Page): Promise<{ width: number; folded: boolean }[]> {
  return page.evaluate(async () => {
    const frames: { width: number; folded: boolean }[] = [];
    const until = performance.now() + 450;
    while (performance.now() < until) {
      await new Promise<void>((nextFrame) => requestAnimationFrame(() => nextFrame()));
      frames.push({
        width: innerWidth,
        folded: document.querySelector('.toolbar-shell')!.classList.contains('toolbar-folded'),
      });
    }
    return frames;
  });
}

async function checkCanvasControls(page: Page, label: string): Promise<void> {
  const controls = page.locator('.canvas-window-controls');
  await controls.getByRole('button', { name: '窗口', exact: true }).waitFor();
  const appearance = await controls.evaluate((group) => {
    const mm = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--mm'));
    return {
      mm,
      bottom: innerHeight - group.getBoundingClientRect().bottom,
      buttons: [...group.children].map((element) => ({
        size: element.getAttribute('data-size'),
        width: element.getBoundingClientRect().width,
        height: element.getBoundingClientRect().height,
      })),
    };
  });
  if (
    appearance.buttons.length !== 3 ||
    appearance.buttons.some(
      (button) =>
        button.size !== 'icon-lg' ||
        Math.abs(button.width - 36 * appearance.mm) > 1 ||
        Math.abs(button.height - 36 * appearance.mm) > 1,
    )
  )
    throw new Error(`Canvas window actions differ from standard buttons: ${JSON.stringify(appearance)}`);
  const viewport = await page.evaluate(() => ({ width: innerWidth, height: innerHeight }));
  const library = (await page.locator('.default-sidebar-trigger').boundingBox())!;
  const more = (await page.getByTestId('main-menu-trigger').boundingBox())!;
  if (
    library.x > viewport.width / 2 ||
    library.y < viewport.height / 2 ||
    more.x < viewport.width / 2 ||
    more.y < viewport.height / 2 ||
    Math.abs(library.x - appearance.bottom) > 1 ||
    Math.abs(viewport.width - more.x - more.width - appearance.bottom) > 1
  )
    throw new Error(`canvas corner entries misplaced: ${JSON.stringify({ library, more, viewport })}`);
  await controls.getByRole('button', { name: '窗口', exact: true }).click();
  const menu = page.getByRole('dialog', { name: '窗口', exact: true });
  await menu.waitFor();
  await shot(page, `canvas-window-popover-${label}`);
  const bounds = (await menu.boundingBox())!;
  const anchor = (await controls.getByRole('button', { name: '窗口', exact: true }).boundingBox())!;
  if (
    bounds.width > 400 ||
    bounds.height > 320 ||
    bounds.y < 0 ||
    bounds.y + bounds.height > anchor.y ||
    anchor.y - bounds.y - bounds.height > 24
  )
    throw new Error(`window menu is not compact and anchored: ${JSON.stringify({ bounds, anchor })}`);
  await page.keyboard.press('Escape');
  await menu.waitFor({ state: 'hidden' });
  await page.getByTestId('main-menu-trigger').click();
  const moreMenu = page.locator('.main-menu-trigger ~ .dropdown-menu');
  await moreMenu.waitFor();
  await shot(page, `canvas-more-menu-${label}`);
  const moreBounds = (await moreMenu.boundingBox())!;
  const moreContent = (await moreMenu.locator('.dropdown-menu-container').boundingBox())!;
  if (
    moreBounds.width > 400 ||
    moreBounds.y < 0 ||
    moreBounds.y + moreBounds.height > more.y + 1 ||
    moreContent.x + moreContent.width > viewport.width ||
    moreContent.width > 400
  )
    throw new Error(
      `main menu is not compact and visible above its trigger: ${JSON.stringify({ moreBounds, moreContent, more })}`,
    );
  await page.getByTestId('main-menu-trigger').click();
  await moreMenu.waitFor({ state: 'hidden' });
}

async function fakeGateway(): Promise<{ url: string; tokens: string[]; close: () => void }> {
  const problem = {
    id: 'cmm-718',
    type: 'choice',
    stem: '如图，AB 是 ⊙O 的直径，弦 CD ⊥ AB 于点 E，若 CD = 8，则 CE 的长是（　　）',
    options: ['2', '4', '6', '8'].map((text, i) => ({ key: 'abcd'[i], text })),
    figures: [],
    knowledgePointIds: ['m9a-circle'],
    bankHit: true,
  };
  const key = {
    problemId: 'cmm-718',
    kind: 'choice',
    option: 'b',
    answerLabel: 'B. 4',
    solution: '由垂径定理，CE = CD / 2 = 4。故选 B.',
    answerStatus: 'corroborated',
  };
  const tokens: string[] = [];
  const archives = new Map<string, ExerciseArchive>();
  const server = createServer((request, response) => {
    tokens.push(request.headers.authorization ?? '');
    const path = new URL(request.url ?? '/', 'http://gateway').pathname;
    const send = (body: unknown) => {
      response.setHeader('content-type', 'application/json');
      response.end(JSON.stringify(body));
    };
    if (request.method === 'GET' && path === '/v1/practice/problems') send({ total: 1, problems: [problem] });
    else if (request.method === 'POST' && path === '/v1/practice/problems') send({ problems: [problem] });
    else if (request.method === 'POST' && path === '/v1/classroom/keys') send({ keys: [key], missing: [] });
    else if (request.method === 'GET' && path === '/v1/classroom/discovery/classes')
      send({
        classes: [
          {
            school: '闭环测试学校',
            grade: 'grade8',
            className: '验证班',
            students: [{ deviceId: '00000000-0000-4000-8000-000000000001', seat: '1', name: '测试学生' }],
          },
        ],
      });
    else if (request.method === 'POST' && path === '/v1/classroom/discovery/rooms') send({ ok: true });
    else if (request.method === 'GET' && path === '/v1/classroom/archives')
      send({
        lessons: [...archives.values()].map(
          ({ lessonId, title, className, startedAt, endedAt, revision, exerciseCount }) => ({
            lessonId,
            title,
            className,
            startedAt,
            endedAt,
            revision,
            exerciseCount,
          }),
        ),
        more: false,
      });
    else if (request.method === 'GET' && archives.has(path.split('/').at(-1) ?? ''))
      send(archives.get(path.split('/').at(-1) ?? ''));
    else if (request.method === 'PUT' && path.startsWith('/v1/classroom/archives/')) {
      const chunks: Buffer[] = [];
      request.on('data', (chunk: Buffer) => chunks.push(chunk));
      request.on('end', () => {
        const archive = JSON.parse(Buffer.concat(chunks).toString()) as ExerciseArchive;
        archives.set(archive.lessonId, archive);
        send({ ok: true });
      });
    } else {
      response.statusCode = 404;
      response.end();
    }
  });
  await new Promise<void>((resolveListen) => server.listen(0, '127.0.0.1', resolveListen));
  const { port } = server.address() as AddressInfo;
  return { url: `http://127.0.0.1:${port}`, tokens, close: () => server.close() };
}

async function main(): Promise<void> {
  mkdirSync(shots, { recursive: true });
  const gateway = await fakeGateway();
  const work = mkdtempSync(join(tmpdir(), 'aiclass-e2e-'));
  const app = await launchBoard({
    args: ['.', `--user-data-dir=${join(work, 'chromium')}`],
    cwd: boardDir,
    env: {
      ...process.env,
      AICLASS_HEADLESS: '1',
      AICLASS_DATA_DIR: join(work, 'hub'),
      AICLASS_HUB_PORT: '0',
      AICLASS_HUB_HOST: '127.0.0.1',
    },
  });
  const mainLog: string[] = [];
  app.process().stdout?.on('data', (chunk: Buffer) => mainLog.push(chunk.toString()));
  app.process().stderr?.on('data', (chunk: Buffer) => mainLog.push(chunk.toString()));
  let sim: ReturnType<typeof spawn> | undefined;
  const simOutputRef = { value: '' };
  try {
    let main: Page | undefined;
    for (let i = 0; i < 100 && main === undefined; i += 1) {
      main = app
        .windows()
        .find(
          (page) =>
            !page.url().includes('#toolbar') && page.url().startsWith(process.env['ELECTRON_RENDERER_URL'] ?? 'app://'),
        );
      if (main === undefined) await sleep(100);
    }
    if (main === undefined) throw new Error('main window not found');
    await main.waitForLoadState('domcontentloaded');
    const errors: string[] = [];
    const observe = (page: Page) => {
      page.on('console', (message) => {
        if (message.type() === 'error') errors.push(message.text());
      });
      page.on('pageerror', (error) => errors.push(String(error)));
    };
    for (const page of app.windows()) observe(page);
    app.on('window', observe);
    await waitView(main, (view) => view.lesson !== null && !view.lesson.ended);
    await main.getByText('还没有学生名单', { exact: true }).waitFor();
    await assertTeachingFrame(main);
    await shot(main, '00-classroom-empty');
    await main.evaluate(() => window.board.command({ c: 'lesson.end' }));
    await main.getByRole('textbox', { name: '这节课的名字（可不填）' }).waitFor({ timeout: 20_000 });
    await main.getByRole('button', { name: '补充学生' }).waitFor({ timeout: 20_000 });
    if (!(await main.getByRole('button', { name: '更多', exact: true }).isDisabled()))
      throw new Error('preclass more entry is a dead click');
    await shot(main, '01-start-empty');
    await assertWindowActions(main);
    const toolbar = app.windows().find((page) => page.url().includes('#toolbar'));
    if (toolbar === undefined) throw new Error('toolbar not found');
    await toolbar.getByRole('button', { name: '画布', exact: true }).waitFor();
    const toolbarTimerDetail = toolbar.locator('[data-tool-id="timer"] .toolbar-tool-meta');
    await toolbarTimerDetail.waitFor({ state: 'detached' });
    const nativeShadow = await app.evaluate(({ BrowserWindow }) => {
      const toolbar = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#toolbar'))!;
      const classroom = BrowserWindow.getAllWindows().find((window) => !window.webContents.getURL().includes('#'))!;
      return (
        toolbar.hasShadow() && classroom.hasShadow() && toolbar.getBackgroundColor() === classroom.getBackgroundColor()
      );
    });
    if (!nativeShadow) throw new Error('Toolbar did not use the common native window shadow and opaque surface');
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    const independentTimer = await toolWindow(app, 'timer');
    await independentTimer.getByRole('button', { name: '自定义', exact: true }).click();
    await independentTimer.getByRole('spinbutton', { name: '分钟', exact: true }).fill('1');
    await independentTimer.getByRole('spinbutton', { name: '秒', exact: true }).fill('15');
    await independentTimer.getByRole('button', { name: '设定时长', exact: true }).click();
    if ((await independentTimer.getByRole('timer').innerText()) !== '01:15')
      throw new Error('Custom timer duration did not update the preview');
    await independentTimer.getByRole('radio', { name: '2 分钟', exact: true }).click();
    await assertTeachingFrame(independentTimer);
    await shot(independentTimer, 'timer-ready');
    const timerLayout = await independentTimer.evaluate(() => {
      const display = document.querySelector('.timer-display')!.getBoundingClientRect();
      const dial = document.querySelector('.timer-dial')!.getBoundingClientRect();
      const digits = document.querySelector('.timer-digits')!.getBoundingClientRect();
      const elapsed = document.querySelector('.timer-elapsed')!.getBoundingClientRect();
      const duration = document.querySelector('.timer-duration')!.getBoundingClientRect();
      const durationStyle = getComputedStyle(document.querySelector('.timer-duration')!);
      const ringStyle = getComputedStyle(document.querySelector('.timer-dial-track')!);
      const digitsStyle = getComputedStyle(document.querySelector('.timer-digits')!);
      return {
        dialInside: dial.top >= display.top && dial.bottom <= display.bottom,
        dialFitsWidth: dial.width <= display.width,
        digitsInside:
          digits.left >= dial.left + 4 &&
          digits.right <= dial.right - 4 &&
          digits.top >= dial.top + 4 &&
          digits.bottom <= dial.bottom - 4 &&
          digits.width <= dial.width - 48,
        elapsedInside: elapsed.top >= display.top + 4 && elapsed.bottom <= display.bottom - 4,
        durationVisible: duration.height > 0,
        durationShadow: durationStyle.boxShadow,
        horizontalProgress: document.querySelector('.timer-progress') !== null,
        ringStroke: Number.parseFloat(ringStyle.strokeWidth),
        dialSize: dial.width,
        digitsFont: Number.parseFloat(digitsStyle.fontSize),
      };
    });
    if (
      !timerLayout.dialInside ||
      !timerLayout.dialFitsWidth ||
      !timerLayout.digitsInside ||
      !timerLayout.elapsedInside ||
      !timerLayout.durationVisible ||
      timerLayout.durationShadow !== 'none' ||
      timerLayout.horizontalProgress ||
      timerLayout.ringStroke <= 4
    )
      throw new Error(`Timer hierarchy does not fit its window: ${JSON.stringify(timerLayout)}`);
    const restoreTimerClock = await independentTimer.evaluateHandle(() => {
      const realNow = Date.now;
      Date.now = () => realNow() - 500;
      return () => {
        Date.now = realNow;
      };
    });
    try {
      await sleep(300);
      await independentTimer.getByRole('button', { name: '开始计时', exact: true }).click();
      await independentTimer.getByRole('button', { name: '暂停计时', exact: true }).waitFor();
      await independentTimer.locator('.timer-duration').waitFor({ state: 'hidden' });
      const digits = await independentTimer.getByRole('timer').innerText();
      if (digits > '02:00') throw new Error(`Timer jumped above its starting duration: ${digits}`);
    } finally {
      await restoreTimerClock.evaluate((restore) => restore());
      await restoreTimerClock.dispose();
    }
    const independentState = await waitView(
      independentTimer,
      (view) => (view.lesson === null || view.lesson.ended) && (view.timer?.endsAt ?? 0) > Date.now(),
    );
    const independentDeadline = independentState.timer!.endsAt!;
    await toolbarTimerDetail.filter({ hasText: /^[1-9]\d*(?::\d{2})?$/ }).waitFor();
    await shot(toolbar, 'toolbar-timer-running');
    const initialDigits = await independentTimer.getByRole('timer').innerText();
    await sleep(1300);
    if ((await independentTimer.getByRole('timer').innerText()) === initialDigits)
      throw new Error('independent timer digits did not count down');
    const runningTimerLayout = await independentTimer.evaluate(() => {
      const display = document.querySelector('.timer-display')!.getBoundingClientRect();
      const dial = document.querySelector('.timer-dial')!.getBoundingClientRect();
      const digits = document.querySelector('.timer-digits')!.getBoundingClientRect();
      const elapsed = document.querySelector('.timer-elapsed')!.getBoundingClientRect();
      const digitsStyle = getComputedStyle(document.querySelector('.timer-digits')!);
      return {
        dialInside: dial.top >= display.top && dial.bottom <= display.bottom,
        digitsInside:
          digits.left >= dial.left + 4 &&
          digits.right <= dial.right - 4 &&
          digits.top >= dial.top + 4 &&
          digits.bottom <= dial.bottom - 4 &&
          digits.width <= dial.width - 48,
        elapsedInside: elapsed.top >= display.top + 4 && elapsed.bottom <= display.bottom - 4,
        dialSize: dial.width,
        digitsFont: Number.parseFloat(digitsStyle.fontSize),
      };
    });
    if (
      !runningTimerLayout.dialInside ||
      !runningTimerLayout.digitsInside ||
      !runningTimerLayout.elapsedInside ||
      runningTimerLayout.dialSize <= timerLayout.dialSize * 1.35 ||
      runningTimerLayout.digitsFont <= timerLayout.digitsFont * 1.15
    )
      throw new Error(`Running timer is not classroom-scaled: ${JSON.stringify(runningTimerLayout)}`);
    await shot(independentTimer, 'timer-before-class-running');
    await assertWindowActions(independentTimer);
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    await main.getByRole('button', { name: '计时', exact: true }).click();
    if ((await independentTimer.evaluate(() => window.board.getView())).timer?.endsAt !== independentDeadline)
      throw new Error('classroom timer entry created a different clock');
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    const preclassPractice = await toolWindow(app, 'practice');
    await preclassPractice.getByRole('region', { name: '练习题组', exact: true }).waitFor();
    await assertTeachingFrame(preclassPractice);
    await shot(preclassPractice, 'practice-before-class');
    const footerBackgrounds = await Promise.all(
      ['查看历史', '窗口', '收起'].map((name) =>
        preclassPractice.getByRole('button', { name, exact: true }).evaluate((button) => ({
          variant: button.dataset['variant'],
          background: getComputedStyle(button).backgroundColor,
        })),
      ),
    );
    if (
      footerBackgrounds.some(
        (button) =>
          button.variant !== 'secondary' ||
          button.background === 'transparent' ||
          button.background === 'rgba(0, 0, 0, 0)',
      )
    )
      throw new Error(`Practice footer lost standard button backgrounds: ${JSON.stringify(footerBackgrounds)}`);

    if (await preclassPractice.getByRole('button', { name: '检查全班', exact: true }).count())
      throw new Error('Duplicate single-question entry remains');
    if (
      await preclassPractice
        .locator('.prepared-footer')
        .getByRole('button', { name: '截图加题', exact: true })
        .isDisabled()
    )
      throw new Error('Preparation is blocked outside class');
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    await toolbar.getByRole('button', { name: '画布', exact: true }).click();
    const preclassCanvas = await toolWindow(app, 'canvas');
    await preclassCanvas.locator('.excalidraw').waitFor({ timeout: 30000 });
    await assertWindowActions(preclassCanvas);
    await canvasTool(preclassCanvas, '数轴');
    if (await preclassCanvas.getByRole('button', { name: '撤销', exact: true }).isDisabled())
      throw new Error('preclass canvas tool did not actually add content');
    await toolbar.getByRole('button', { name: '画布', exact: true }).click();
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    const preparedTool = await toolWindow(app, 'practice');
    await preparedTool.locator('.prepared-footer').getByRole('button', { name: '截图加题', exact: true }).waitFor();
    await assertTeachingFrame(preparedTool);
    await assertWindowActions(preparedTool);
    const preparedWindow = await app.browserWindow(preparedTool);
    const preparedBounds = await preparedWindow.evaluate((window: BrowserWindow) => window.getBounds());
    await toolbar.getByRole('button', { name: '画布', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.activeTool === 'canvas');
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    await waitView(
      toolbar,
      (view) =>
        view.window?.activeTool === 'practice' &&
        view.window.windows.filter((window) => ['practice', 'canvas'].includes(window.kind) && window.visible)
          .length === 2,
    );
    await toolbar.locator('[data-tool-id="practice"][aria-pressed="true"]').waitFor();
    await shot(toolbar, 'toolbar-prepared-foreground');
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    await waitView(
      toolbar,
      (view) => view.window?.windows.find((window) => window.kind === 'practice')?.visible === false,
    );
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    await waitView(
      toolbar,
      (view) => view.window?.windows.find((window) => window.kind === 'practice')?.visible === true,
    );
    if (
      (await toolWindow(app, 'practice')) !== preparedTool ||
      JSON.stringify(await preparedWindow.evaluate((window: BrowserWindow) => window.getBounds())) !==
        JSON.stringify(preparedBounds)
    )
      throw new Error('Toolbar switch recreated or moved preparation');
    await preparedTool.evaluate(() => window.board.command({ c: 'window.hide' }));
    await preclassCanvas.evaluate(() => window.board.command({ c: 'window.hide' }));
    const toolbarLayout = async () =>
      toolbar.locator('.toolbar').evaluate((nav) => ({
        width: nav.clientWidth,
        slots: nav.querySelectorAll('[data-tool-id]').length,
        overflow: nav.scrollWidth > nav.clientWidth,
        buttons: [...nav.querySelectorAll('button')]
          .filter((button) => button.dataset['toolId'] !== 'task')
          .map((button) => ({
            name: button.getAttribute('aria-label') ?? button.textContent?.trim(),
            x: button.getBoundingClientRect().x,
            y: button.getBoundingClientRect().y,
          })),
      }));
    const toolNames = () =>
      toolbar
        .locator('.toolbar-tools .toolbar-tool')
        .evaluateAll((buttons) => buttons.map((button) => button.getAttribute('data-tool-id')));
    const defaultNames = await toolNames();
    const windowsBeforeEdit = (await toolbar.evaluate(() => window.board.getView())).window?.windows;
    const sourceTool = toolbar.getByRole('button', { name: '课堂', exact: true });
    const sourceBox = (await sourceTool.boundingBox())!;
    const targetBox = (await toolbar.getByRole('button', { name: '折叠', exact: true }).boundingBox())!;
    await toolbar.mouse.move(sourceBox.x + sourceBox.width / 2, sourceBox.y + sourceBox.height / 2);
    if ((await sourceTool.evaluate((button) => getComputedStyle(button).cursor)) !== 'pointer')
      throw new Error('Toolbar idle cursor is not pointer');
    await toolbar.mouse.down();
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    if ((await sourceTool.evaluate((button) => getComputedStyle(button).cursor)) !== 'grabbing')
      throw new Error('Toolbar lifted cursor is not grabbing');
    await toolbar.mouse.move(sourceBox.x + sourceBox.width / 2 + 6, sourceBox.y + sourceBox.height / 2);
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    await toolbar.mouse.move(targetBox.x + targetBox.width / 2, targetBox.y + targetBox.height / 2, { steps: 12 });
    const overlay = await toolbar.locator('.toolbar-drag-overlay').boundingBox();
    if (overlay === null || Math.abs(overlay.x + overlay.width / 2 - (targetBox.x + targetBox.width / 2)) > 2)
      throw new Error('drag overlay lags behind pointer');
    await shot(toolbar, 'toolbar-reorder-lifted');
    await toolbar.mouse.up();
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor({ state: 'hidden' });
    const windowsAfterEdit = (await toolbar.evaluate(() => window.board.getView())).window?.windows;
    if (JSON.stringify(windowsBeforeEdit) !== JSON.stringify(windowsAfterEdit))
      throw new Error('drag toggled a window');
    const reorderedNames = await toolNames();
    if (JSON.stringify(defaultNames) === JSON.stringify(reorderedNames))
      throw new Error('hold and drag did not move tool');
    await toolbar.reload();
    await toolbar.getByRole('button', { name: '画布', exact: true }).waitFor();
    if (JSON.stringify(await toolNames()) !== JSON.stringify(reorderedNames))
      throw new Error('tool order was not saved');
    await shot(toolbar, 'toolbar-reorder-saved');
    await toolbar.getByRole('button', { name: '课堂', exact: true }).focus();
    await toolbar.keyboard.press('Space');
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    await sleep(100);
    await toolbar.keyboard.press('ArrowLeft');
    await sleep(100);
    await toolbar.keyboard.press('Escape');
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor({ state: 'hidden' });
    if (JSON.stringify(await toolNames()) !== JSON.stringify(reorderedNames))
      throw new Error('cancel changed tool order');
    await toolbar.getByRole('button', { name: '课堂', exact: true }).focus();
    await toolbar.keyboard.press('Space');
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    await sleep(100);
    await toolbar.keyboard.press('ArrowLeft');
    await sleep(100);
    await toolbar.keyboard.press('Space');
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor({ state: 'hidden' });
    if (JSON.stringify(await toolNames()) === JSON.stringify(reorderedNames))
      throw new Error('keyboard reorder failed');
    await toolbar.evaluate(() => localStorage.removeItem('aiclass.toolbar.tools.v3'));
    await toolbar.reload();
    await toolbar.getByRole('button', { name: '画布', exact: true }).waitFor();
    const initialToolbarLayout = await toolbarLayout();
    if (initialToolbarLayout.overflow) throw new Error('toolbar initially overflows');
    const widths = await toolbar
      .locator('.toolbar-tools .toolbar-tool')
      .evaluateAll((buttons) => buttons.map((button) => button.getBoundingClientRect().width));
    if (widths.length !== 11 || Math.max(...widths) - Math.min(...widths) > 1)
      throw new Error('toolbar buttons are not equal width');
    const moreBox = (await toolbar.getByRole('button', { name: '更多', exact: true }).boundingBox())!;
    const firstBox = (await toolbar.getByRole('button', { name: '课堂', exact: true }).boundingBox())!;
    await toolbar.mouse.move(moreBox.x + moreBox.width / 2, moreBox.y + moreBox.height / 2);
    await toolbar.mouse.down();
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    await toolbar.mouse.move(firstBox.x + firstBox.width / 2, firstBox.y + firstBox.height / 2, { steps: 12 });
    await toolbar.mouse.up();
    if ((await toolbar.evaluate(() => window.board.getView())).window?.toolbar.panelOpen)
      throw new Error('dragging more opened panel');
    if ((await toolbar.locator('.toolbar-tools .toolbar-tool').first().getAttribute('data-tool-id')) !== 'more')
      throw new Error('more cannot move to first slot');
    await toolbar.evaluate(() => localStorage.removeItem('aiclass.toolbar.tools.v3'));
    await toolbar.reload();
    await toolbar.getByRole('button', { name: '画布', exact: true }).waitFor();

    const settleToolbar = async () => {
      await toolbar.waitForFunction(() =>
        [...document.querySelectorAll('.toolbar-tools, .toolbar-slot .toolbar-tool')].every((element) =>
          element.getAnimations().every((animation) => animation.playState !== 'running'),
        ),
      );
    };
    const toolbarLayouts = new Map([
      [`${initialToolbarLayout.width}:${initialToolbarLayout.slots}`, initialToolbarLayout],
    ]);
    const assertToolbarStable = async () => {
      await settleToolbar();
      const layout = await toolbarLayout();
      if (layout.overflow) throw new Error('toolbar overflows during class');
      const key = `${layout.width}:${layout.slots}`;
      const baseline = toolbarLayouts.get(key);
      if (!baseline) {
        toolbarLayouts.set(key, layout);
        return;
      }
      if (
        layout.buttons.length !== baseline.buttons.length ||
        layout.buttons.some(
          (button, i) =>
            Math.abs(button.x - baseline.buttons[i]!.x) > 1 || Math.abs(button.y - baseline.buttons[i]!.y) > 1,
        )
      )
        throw new Error(
          `toolbar controls shifted with classroom status: ${JSON.stringify({ before: baseline, after: layout })}`,
        );
    };
    const cornerGeometry = await toolbar.evaluate(() => {
      const shell = document.querySelector('.toolbar-shell')!;
      const button = document.querySelector('.toolbar-tool')!;
      return {
        outer: parseFloat(getComputedStyle(shell).borderTopRightRadius),
        inner: parseFloat(getComputedStyle(button).borderTopRightRadius),
      };
    });
    if (Math.abs(cornerGeometry.outer - cornerGeometry.inner - 8) > 0.5)
      throw new Error('accepted concentric corners changed');
    await shot(toolbar, 'toolbar-01-idle');
    await checkToolbarDragRegion(toolbar);
    await toolbar.emulateMedia({ reducedMotion: 'reduce' });
    const foldElement = await toolbar.getByRole('button', { name: '折叠', exact: true }).elementHandle();
    const collapseFrames = toolbarTransitionFrames(toolbar);
    await toolbar.getByRole('button', { name: '折叠', exact: true }).click();
    await toolbar.getByRole('button', { name: '展开', exact: true }).waitFor();
    if (!(await foldElement?.evaluate((button) => button.isConnected && button.getAttribute('aria-label') === '展开')))
      throw new Error('fold toggle was replaced with a different button');
    const foldedIdleBounds = await toolbar.locator('.toolbar').boundingBox();
    if (foldedIdleBounds === null || foldedIdleBounds.width !== 200 || foldedIdleBounds.height !== 64)
      throw new Error('folded toolbar is not compact');
    if (
      (await toolbar.locator('[data-tool-id="fold"]').evaluate((button) => getComputedStyle(button).animationName)) !==
      'none'
    )
      throw new Error('fold ignores reduced motion');
    if ((await toolbar.locator('[data-tool-id="fold"] svg').count()) !== 0)
      throw new Error('folded toolbar contains a decorative icon');
    const foldedButton = await toolbar.locator('[data-tool-id="fold"]').boundingBox();
    const foldedTools = await toolbar.locator('.toolbar-tools').boundingBox();
    if (
      foldedButton === null ||
      foldedTools === null ||
      foldedButton.width < 80 ||
      Math.abs(foldedButton.width - foldedTools.width) > 1 ||
      Math.abs(foldedButton.x - foldedTools.x) > 1
    )
      throw new Error(`folded expand button has incorrect width: ${JSON.stringify(foldedButton)}`);
    await shot(toolbar, 'toolbar-folded-idle');
    await checkToolbarDragRegion(toolbar);
    const foldedViewportWidth = await toolbar.evaluate(() => innerWidth);
    const collapsedFrames = await collapseFrames;
    if (
      !collapsedFrames.some((frame) => frame.folded) ||
      collapsedFrames.some((frame) => frame.width < initialToolbarLayout.width - 1 && !frame.folded)
    )
      throw new Error(`native shrink painted the old expanded state: ${JSON.stringify(collapsedFrames)}`);
    const expandFrames = toolbarTransitionFrames(toolbar);
    await toolbar.getByRole('button', { name: '展开', exact: true }).click();
    await toolbar.getByRole('button', { name: '更多', exact: true }).waitFor();
    if (!(await foldElement?.evaluate((button) => button.isConnected && button.getAttribute('aria-label') === '折叠')))
      throw new Error('expand replaced the fold toggle');
    await checkToolbarDragRegion(toolbar);
    const expandedFrames = await expandFrames;
    if (
      !expandedFrames.some((frame) => !frame.folded) ||
      expandedFrames.some((frame) => frame.width > foldedViewportWidth + 1 && frame.folded)
    )
      throw new Error(`native expansion painted the old folded state: ${JSON.stringify(expandedFrames)}`);
    await toolbar.emulateMedia({ reducedMotion: 'no-preference' });

    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((item) => item.webContents.getURL().endsWith('#toolbar'))!;
      window.setBounds({ ...window.getBounds(), width: 664, height: 144 });
    });
    await sleep(250);
    const narrowLayout = await toolbarLayout();
    await checkToolbarDragRegion(toolbar);
    const narrowClipped = await toolbar.locator('.toolbar').evaluate((nav) =>
      [...nav.querySelectorAll('button')].some((button) => {
        const bounds = button.getBoundingClientRect();
        return bounds.right > window.innerWidth || bounds.bottom > window.innerHeight;
      }),
    );
    if (narrowLayout.overflow || narrowClipped) throw new Error('narrow toolbar hides controls');
    await shot(toolbar, 'toolbar-02-narrow');
    await toolbar.evaluate(() => window.board.command({ c: 'window.anchor', anchor: 'center' }));
    await sleep(250);

    await main.getByRole('button', { name: '补充学生' }).click();
    const rosterSheet = main.getByRole('dialog', { name: '补充学生' });
    await rosterSheet.getByRole('textbox', { name: '班级（如 初二（3）班）' }).fill('初二（3）班');
    const rosterText = rosterSheet.locator('textarea');
    await rosterText.fill(
      ['座号\t姓名', '1\t学生1', ...Array.from({ length: 7 }, (_, i) => `学生${i + 2}`)].join('\n'),
    );
    await rosterText.click();
    const rosterLayout = await rosterText.evaluate((field) => {
      const footer = field.closest('[role="dialog"]')!.querySelector('.sheet-footer')!;
      const body = field.closest('.sheet-body')!;
      const [close, save] = footer.querySelectorAll('button');
      const style = getComputedStyle(field);
      return {
        insetFocus: style.outlineStyle === 'solid' && parseFloat(style.outlineOffset) < 0 && style.boxShadow === 'none',
        bodyOverflowX: getComputedStyle(body).overflowX,
        bodyFits: body.scrollWidth <= body.clientWidth,
        aligned: Math.abs(save!.getBoundingClientRect().right - field.getBoundingClientRect().right) < 1,
        grouped:
          Math.abs(
            save!.getBoundingClientRect().left -
              close!.getBoundingClientRect().right -
              parseFloat(getComputedStyle(footer).columnGap),
          ) < 1,
      };
    });
    if (
      !rosterLayout.insetFocus ||
      rosterLayout.bodyOverflowX === 'hidden' ||
      !rosterLayout.bodyFits ||
      !rosterLayout.aligned ||
      !rosterLayout.grouped
    )
      throw new Error(`roster dialog focus or footer geometry: ${JSON.stringify(rosterLayout)}`);
    const rosterClose = rosterSheet.getByRole('button', { name: '关闭' });
    await rosterText.press('Tab');
    if (!(await rosterClose.evaluate((button) => button.matches(':focus-visible'))))
      throw new Error('roster dialog lost keyboard focus indicator');
    await rosterSheet.getByRole('button', { name: '添加 8 人' }).click();
    await waitView(main, (view) => view.roster.students.length === 8);
    await main.getByRole('button', { name: '连接设置' }).click();
    const gatewaySheet = main.getByRole('dialog');
    await gatewaySheet.getByRole('textbox', { name: '网关地址' }).fill(gateway.url);
    await gatewaySheet.locator('input[type="password"]').fill('tok-board-0123456789');
    await gatewaySheet.getByRole('button', { name: '保存' }).click();
    await waitView(main, (view) => view.gateway?.url === gateway.url);
    await gatewaySheet.waitFor({ state: 'detached' });
    await main.getByRole('textbox', { name: '这节课的名字（可不填）' }).fill('一次函数（第 2 课时）');
    await shot(main, '02-start-roster');
    await main.getByRole('button', { name: '上课' }).click();
    const started = await waitView(main, (view) => view.lesson?.joinLink != null);
    await toolbar.waitForFunction(() => !document.querySelector('[data-tool-id="task"]'));
    if (await toolbar.getByRole('button', { name: '出题', exact: true }).count())
      throw new Error('Duplicate preparation task remains');
    await toolbar.getByRole('button', { name: '练习', exact: true }).waitFor();
    if (Math.abs(started.lesson!.timer!.endsAt! - independentDeadline) > 100)
      throw new Error('starting lesson reset independent timer');
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    await independentTimer.getByRole('button', { name: '结束计时', exact: true }).click();
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    await main.getByRole('button', { name: '扫码补充', exact: true }).click();
    const joinCode = main.getByRole('dialog', { name: '扫码加入', exact: true });
    await joinCode.getByRole('img', { name: '扫码加入', exact: true }).waitFor();
    if (!(await joinCode.getByRole('button', { name: '复制加入链接' }).isEnabled()))
      throw new Error('A valid join code has no copy action');
    await shot(main, '03-join-qr');
    await joinCode.getByRole('button', { name: '关闭', exact: true }).click();

    const dart = process.env['DART'] ?? 'dart';
    sim = spawn(
      dart,
      [
        'run',
        'bin/classroom_sim.dart',
        '--link',
        started.lesson!.joinLink!,
        '--students',
        String(STUDENTS),
        '--think-ms',
        '800',
      ],
      {
        cwd: dartDir,
      },
    );
    sim.stdout?.on('data', (chunk: Buffer) => (simOutputRef.value += chunk.toString()));
    sim.stderr?.on('data', (chunk: Buffer) => (simOutputRef.value += chunk.toString()));

    await waitView(main, (view) => (view.lesson?.pending.length ?? 0) >= STUDENTS, 60_000);
    await shot(main, '04-join-pending');
    const confirms = main.getByRole('button', { name: '确认' });
    for (let left = STUDENTS; left > 0; left -= 1) {
      await confirms.first().click();
      for (let i = 0; i < 100 && (await confirms.count()) >= left; i += 1) await sleep(50);
    }
    await waitView(main, (view) => view.lesson?.counts.online === STUDENTS);
    await main.getByRole('progressbar', { name: '加入进度' }).waitFor();
    const seats = main.getByRole('region', { name: '全班座位' });
    if ((await seats.getByRole('button', { name: /未加入$/ }).count()) !== 8 - STUDENTS)
      throw new Error('The seat map does not distinguish unjoined students');
    await seats.getByRole('button', { name: '1 号座位 在线' }).click();
    const student = main.getByRole('dialog', { name: '1 学生1' });
    await student.getByRole('button', { name: '关闭', exact: true }).click();
    await shot(main, '05-joined');
    await main.getByRole('button', { name: '补充学生', exact: true }).click();
    const supplement = main.getByRole('dialog', { name: '补充学生', exact: true });
    const names = supplement.getByRole('textbox', { name: '学生姓名' });
    await names.fill('张三\n1 李四');
    await supplement
      .getByRole('alert')
      .getByText(/1 号座位已被使用/)
      .waitFor();
    if (!(await supplement.getByRole('button', { name: '添加学生' }).isDisabled()))
      throw new Error('A supplement with a seat conflict can still be saved');
    await names.fill('张三\n李四');
    await supplement.getByRole('button', { name: '添加 2 人' }).waitFor();
    await shot(main, '05-supplement-input');
    await supplement.getByRole('button', { name: '添加 2 人' }).click();
    const afterSupplement = await waitView(main, (view) => view.roster.students.length === 10);
    if (
      afterSupplement.roster.students.find(({ seat }) => seat === '9')?.name !== '张三' ||
      afterSupplement.roster.students.find(({ seat }) => seat === '10')?.name !== '李四'
    )
      throw new Error('Supplementing the roster did not assign available seats');
    if (
      afterSupplement.lesson?.counts.online !== STUDENTS ||
      afterSupplement.roster.students[0]?.name !== '学生1' ||
      !afterSupplement.roster.students[0]?.bound
    )
      throw new Error('Supplementing the roster changed existing student bindings');
    await shot(main, '05-supplement-added');
    await assertToolbarStable();
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    const timer = await toolWindow(app, 'timer');
    await timer.getByRole('button', { name: '开始计时', exact: true }).click();
    const timed = await waitView(timer, (view) => view.lesson?.timer != null);
    const timerEndsAt = timed.lesson!.timer!.endsAt;
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.windows.find((item) => item.kind === 'timer')?.visible === false);
    if ((await timer.evaluate(() => window.board.getView())).lesson?.timer?.endsAt !== timerEndsAt)
      throw new Error('toolbar toggle stopped timer');
    await toolbar.getByRole('button', { name: '计时', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.windows.find((item) => item.kind === 'timer')?.visible === true);
    if ((await timer.evaluate(() => window.board.getView())).lesson?.timer?.endsAt !== timerEndsAt)
      throw new Error('opening timer reset the countdown');
    await shot(timer, 'toolbar-03-timer');
    await assertToolbarStable();
    await toolbar.getByRole('button', { name: '折叠', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.toolbar.folded === true);
    await toolbar.getByRole('button', { name: '展开', exact: true }).waitFor();
    const exitDelays = await toolbar
      .locator('.toolbar-slot:not([data-tool-slot="fold"]) .toolbar-tool')
      .evaluateAll((buttons) => buttons.map((button) => getComputedStyle(button).transitionDelay));
    const foldingTools = defaultNames.filter((id) => id !== 'task' && id !== 'fold').length;
    if (exitDelays.length !== foldingTools || new Set(exitDelays).size !== foldingTools)
      throw new Error('stagger transition not restored');
    const opacitySamples = await toolbar
      .locator('.toolbar-slot:not([data-tool-slot="fold"]) .toolbar-tool')
      .evaluateAll(async (buttons) => {
        await new Promise((resolve) => setTimeout(resolve, 60));
        return buttons.map((button) => Number(getComputedStyle(button).opacity));
      });
    if (!opacitySamples.some((value) => value > 0 && value < 1))
      throw new Error('collapse opacity has no intermediate values');
    await settleToolbar();
    await shot(toolbar, 'toolbar-04-folded');
    await toolbar.getByRole('button', { name: '展开', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.toolbar.folded === false);
    await toolbar.getByRole('button', { name: '更多', exact: true }).waitFor();
    await assertToolbarStable();
    const beforePanel = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((item) => item.webContents.getURL().endsWith('#toolbar'))!
        .getBounds(),
    );
    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    const popup = await toolWindow(app, 'toolbar-panel');
    await popup.getByRole('button', { name: '画布与练习并排', exact: true }).waitFor();
    const duringPanel = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((item) => item.webContents.getURL().endsWith('#toolbar'))!
        .getBounds(),
    );
    if (JSON.stringify(beforePanel) !== JSON.stringify(duringPanel)) throw new Error('opening popup resized toolbar');
    await popup.waitForFunction(() => !document.querySelector('[data-entering]'));
    const panelLayout = await popup.locator('.toolbar-popup-sheet').evaluate((dialog) => {
      const padding = parseFloat(getComputedStyle(dialog).paddingLeft);
      const group = dialog.querySelector('.toolbar-panel-placement')!;
      return {
        defaultButtons: [...dialog.querySelectorAll('button')].every(
          (button) => button.getAttribute('data-size') === 'default',
        ),
        padding,
        groupGap: parseFloat(getComputedStyle(group).gap),
        expectedPadding: parseFloat(getComputedStyle(dialog).rowGap),
        expectedGap: parseFloat(getComputedStyle(dialog.querySelector('.toolbar-panel-footer')!).gap),
        compact: innerWidth <= 480 * parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--mm')),
      };
    });
    if (
      !panelLayout.defaultButtons ||
      !panelLayout.compact ||
      Math.abs(panelLayout.padding - panelLayout.expectedPadding) > 1 ||
      Math.abs(panelLayout.groupGap - panelLayout.expectedGap) > 1
    )
      throw new Error(`Toolbar menu spacing inconsistent: ${JSON.stringify(panelLayout)}`);
    await shot(popup, 'toolbar-05-more');
    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((item) =>
        item.webContents.getURL().endsWith('#toolbar-panel'),
      )!;
      window.setBounds({ ...window.getBounds(), width: 320, height: 240 });
    });
    const smallMenu = await popup.locator('.toolbar-panel-footer').evaluate((footer) =>
      [...footer.querySelectorAll('button')].every((button) => {
        const box = button.getBoundingClientRect();
        return box.left >= 0 && box.right <= innerWidth && box.top >= 0 && box.bottom <= innerHeight;
      }),
    );
    if (!smallMenu) throw new Error('Small toolbar menu actions clipped');
    await shot(popup, 'toolbar-more-small');
    await popup.keyboard.press('Escape');
    await waitView(toolbar, (view) => view.window?.toolbar.panelOpen === false);
    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    await popup.getByRole('button', { name: '退出应用', exact: true }).click();
    await popup.getByRole('button', { name: '下课并退出', exact: true }).waitFor();
    const confirmBounds = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((item) => item.webContents.getURL().endsWith('#toolbar'))!
        .getBounds(),
    );
    if (JSON.stringify(beforePanel) !== JSON.stringify(confirmBounds))
      throw new Error('quit confirmation resized toolbar');
    await popup.keyboard.press('Escape');
    await waitView(toolbar, (view) => view.window?.toolbar.panelOpen === false);
    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    await popup.getByRole('button', { name: '画布与练习并排', exact: true }).waitFor();
    if (app.windows().filter((page) => page.url().endsWith('#toolbar-panel')).length !== 1)
      throw new Error('duplicate toolbar popup');
    await popup.getByRole('button', { name: '关闭', exact: true }).click();
    const afterPanel = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((item) => item.webContents.getURL().endsWith('#toolbar'))!
        .getBounds(),
    );
    if (JSON.stringify(beforePanel) !== JSON.stringify(afterPanel))
      throw new Error('toolbar position changed after closing menu');
    await toolbar.getByRole('button', { name: '收起全部', exact: true }).click();
    const courseware = await toolbar.evaluate(() => window.board.getView());
    if (courseware.window?.windows.some((item) => item.kind !== 'toolbar' && item.visible))
      throw new Error('courseware action left content windows visible');
    if (courseware.lesson?.timer?.endsAt !== timerEndsAt) throw new Error('return to courseware stopped timer');
    const hideAll = toolbar.locator('[data-tool-id="courseware"][data-action-disabled="true"]');
    await hideAll.waitFor();
    if (await hideAll.evaluate((button) => (button as HTMLButtonElement).disabled))
      throw new Error('Unavailable action disabled toolbar sorting');
    await hideAll.click();
    const hiddenWindows = (await toolbar.evaluate(() => window.board.getView())).window?.windows;
    const hideBox = (await hideAll.boundingBox())!;
    const firstTool = (await toolbar.locator('.toolbar-tools .toolbar-tool').first().boundingBox())!;
    await toolbar.mouse.move(hideBox.x + hideBox.width / 2, hideBox.y + hideBox.height / 2);
    await toolbar.mouse.down();
    await toolbar.locator('.toolbar-slot[data-tool-slot="courseware"][data-dragging="true"]').waitFor();
    await toolbar.mouse.move(firstTool.x + firstTool.width / 2, firstTool.y + firstTool.height / 2, { steps: 12 });
    await toolbar.mouse.up();
    if ((await toolbar.locator('.toolbar-tools .toolbar-tool').first().getAttribute('data-tool-id')) !== 'courseware')
      throw new Error('Unavailable hide-all action cannot be reordered');
    if (
      JSON.stringify((await toolbar.evaluate(() => window.board.getView())).window?.windows) !==
      JSON.stringify(hiddenWindows)
    )
      throw new Error('Sorting an unavailable action changed window state');
    await toolbar.reload();
    await toolbar.getByRole('button', { name: '收起全部', exact: true }).waitFor();
    if ((await toolbar.locator('.toolbar-tools .toolbar-tool').first().getAttribute('data-tool-id')) !== 'courseware')
      throw new Error('Unavailable action order did not persist');
    await toolbar.evaluate(() => localStorage.removeItem('aiclass.toolbar.tools.v3'));
    await toolbar.reload();
    await toolbar.getByRole('button', { name: '课堂', exact: true }).waitFor();
    await toolbar.getByRole('button', { name: '课堂', exact: true }).click();
    await timer.getByRole('button', { name: '暂停计时', exact: true }).click();
    const pausedTimer = await waitView(timer, (view) => !!view.timer?.pausedMs && view.lesson?.timer?.endsAt === null);
    await toolbarTimerDetail.filter({ hasText: /^暂停 · [1-9]\d*(?::\d{2})?$/ }).waitFor();
    await timer.reload();
    await timer.getByRole('button', { name: '继续计时', exact: true }).waitFor();
    if ((await timer.evaluate(() => window.board.getView())).timer?.pausedMs !== pausedTimer.timer?.pausedMs)
      throw new Error('Reload changed the paused duration');
    await shot(timer, 'timer-paused');
    await timer.getByRole('button', { name: '继续计时', exact: true }).click();
    const resumedTimer = await waitView(timer, (view) => !!view.timer?.endsAt && !!view.lesson?.timer?.endsAt);
    if (Math.abs(resumedTimer.timer!.endsAt! - Date.now() - pausedTimer.timer!.pausedMs!) > 1000)
      throw new Error('Resuming timer did not use the paused duration');
    await timer.getByRole('button', { name: '结束计时', exact: true }).click();
    await toolbarTimerDetail.waitFor({ state: 'detached' });
    await timer.evaluate(() => window.board.command({ c: 'timer.set', seconds: 2, label: null }));
    await toolbarTimerDetail.waitFor();
    await timer.getByText('时间到', { exact: true }).waitFor();
    await toolbarTimerDetail.waitFor({ state: 'detached', timeout: 3000 });
    await shot(toolbar, 'toolbar-timer-finished');
    await shot(timer, 'timer-finished');
    await timer.getByRole('radio', { name: '2 分钟', exact: true }).click();
    if ((await timer.getByRole('timer').innerText()) !== '02:00')
      throw new Error('expired timer does not preview new duration');
    await timer.reload();
    await timer.getByRole('button', { name: '开始计时', exact: true }).waitFor();
    if ((await timer.getByRole('radio', { name: '2 分钟', exact: true }).getAttribute('aria-checked')) !== 'true')
      throw new Error('timer duration did not survive renderer reload');
    await timer.getByRole('button', { name: '开始计时', exact: true }).click();
    const restartedTimer = await waitView(timer, (view) => (view.lesson?.timer?.endsAt ?? 0) > Date.now() + 110000);
    if (restartedTimer.lesson!.timer!.endsAt! > Date.now() + 121000)
      throw new Error('timer restarted with wrong duration');
    await timer.getByRole('button', { name: '结束计时', exact: true }).click();
    await assertToolbarStable();

    const classroom = main;
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const practice = await toolWindow(app, 'practice');
    main = practice;
    const exercisePrep = practice;
    await exercisePrep.evaluate(async () => {
      const view = await window.board.getView();
      const folderId = view.preparation!.activeId;
      await window.board.command({
        c: 'prepared.save',
        folderId,
        value: {
          drafts: [
            {
              kind: 'choice',
              source: 'teacher',
              problemId: 'paper-e2e-1',
              printedNumber: 12,
              problemType: 'choice',
              stem: '请对照线下题目作答',
              options: ['a', 'b', 'c', 'd'].map((key) => ({ key, text: '' })),
              figureUrls: [],
              kp: [],
              difficulty: 2,
              aiGenerated: false,
              key: { kind: 'choice', option: 'b', answerLabel: 'B', keyStatus: 'teacher_confirmed' },
            },
          ],
          allowChange: false,
          timerSeconds: null,
        },
      });
    });
    await exercisePrep.getByRole('button', { name: '编辑第 12 题', exact: true }).click();
    const liveEditor = exercisePrep.getByRole('dialog', { name: '编辑备课题目', exact: true });
    if (await liveEditor.getByRole('button', { name: /^(窗口|收起)$/ }).count())
      throw new Error('Question editor contains window-level controls');
    await liveEditor.getByRole('textbox').fill('一次函数 · 第 3 页');
    await shot(exercisePrep, '06-question-editor');
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    await waitView(
      practice,
      (view) => view.window?.windows.find((window) => window.kind === 'practice')?.visible === false,
    );
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    await waitView(
      practice,
      (view) => view.window?.windows.find((window) => window.kind === 'practice')?.visible === true,
    );
    if (app.windows().some((page) => page.url().endsWith('#prepared')))
      throw new Error('Editing created a separate preparation window');
    await classroom.getByRole('button', { name: '画布', exact: true }).click();
    const canvas = await toolWindow(app, 'canvas');
    await canvas.locator('.excalidraw').waitFor({ timeout: 30_000 });
    await checkCanvasControls(canvas, 'large');
    await canvas.locator('.App-toolbar__extra-tools-trigger').click();
    const teachingMenu = canvas.locator('.App-toolbar__extra-tools-dropdown');
    for (const name of ['方格', '坐标系', '数轴', '田字格', '插入题目', '公式', '函数图']) {
      const item = teachingMenu.getByRole('button', { name, exact: true });
      await item.waitFor();
      if (!(await item.getAttribute('class'))?.includes('dropdown-menu-item'))
        throw new Error(`${name} is not a native canvas menu item`);
      if ((await canvas.locator('.canvas-bar').getByRole('button', { name, exact: true }).count()) !== 0)
        throw new Error(`${name} duplicated in canvas footer`);
    }
    await shot(canvas, 'canvas-teaching-menu');
    const grid = teachingMenu.getByRole('button', { name: '方格', exact: true });
    if ((await grid.getAttribute('aria-pressed')) !== 'false') throw new Error('grid initially on');
    await grid.click();
    await teachingMenu.waitFor({ state: 'hidden' });
    await canvas.locator('.App-toolbar__extra-tools-trigger').click();
    if ((await grid.getAttribute('aria-pressed')) !== 'true') throw new Error('grid menu state not updated');
    await canvas.keyboard.press('Escape');
    await teachingMenu.waitFor({ state: 'hidden' });
    await canvas.locator('.excalidraw').press('ControlOrMeta+Quote');
    await canvas.locator('.App-toolbar__extra-tools-trigger').click();
    if ((await grid.getAttribute('aria-pressed')) !== 'false') throw new Error('native grid state not reflected');
    await canvas.keyboard.press('Escape');
    await canvasTool(canvas, '数轴');
    await canvasTool(canvas, '田字格');
    await canvasTool(canvas, '坐标系');
    const canvasBounds = await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((item) => item.webContents.getURL().endsWith('#canvas'))!;
      const bounds = window.getBounds();
      window.setBounds({ ...bounds, width: 900, height: 480 });
      return bounds;
    });
    await sleep(250);
    await checkCanvasControls(canvas, 'small');
    await canvas.locator('.App-toolbar__extra-tools-trigger').click();
    const menuBounds = await teachingMenu.boundingBox();
    const hostBounds = await canvas.locator('.canvas-host').boundingBox();
    if (
      menuBounds === null ||
      hostBounds === null ||
      menuBounds.y + menuBounds.height > hostBounds.y + hostBounds.height + 1
    )
      throw new Error('canvas menu overlaps footer in a small window');
    const scrollable = await teachingMenu
      .locator('.dropdown-menu-container')
      .evaluate((element) => element.scrollHeight > element.clientHeight);
    if (!scrollable) throw new Error('small canvas menu does not expose scrolling');
    await teachingMenu.getByTestId('toolbar-laser').scrollIntoViewIfNeeded();
    await shot(canvas, 'canvas-teaching-menu-small');
    await teachingMenu.getByTestId('toolbar-laser').click();
    await teachingMenu.waitFor({ state: 'hidden' });
    if (!(await canvas.locator('.App-toolbar__extra-tools-trigger--selected').isVisible()))
      throw new Error('native laser tool no longer selectable');
    await canvas.getByTestId('toolbar-selection').locator('..').click();
    await app.evaluate(({ BrowserWindow }, bounds) => {
      BrowserWindow.getAllWindows()
        .find((item) => item.webContents.getURL().endsWith('#canvas'))!
        .setBounds(bounds);
    }, canvasBounds);
    await classroom.evaluate(() => window.board.command({ c: 'window.arrange' }));
    const geometry = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows().map((window) => ({
        id: window.id,
        url: window.webContents.getURL(),
        bounds: window.getBounds(),
        parent: window.getParentWindow()?.id,
        top: window.isAlwaysOnTop(),
      })),
    );
    const canvasGeometry = geometry.find((item) => item.url.endsWith('#canvas'))!;
    const practiceGeometry = geometry.find((item) => item.url.endsWith('#practice'))!;
    if (
      canvasGeometry.id === practiceGeometry.id ||
      canvasGeometry.parent !== undefined ||
      practiceGeometry.parent !== undefined
    )
      throw new Error('tools are not independent top-level windows');
    if (canvasGeometry.bounds.x + canvasGeometry.bounds.width > practiceGeometry.bounds.x)
      throw new Error('arranged windows overlap');
    if (canvasGeometry.top || practiceGeometry.top) throw new Error('content tools should not stay on top');
    const paperStem = liveEditor.getByRole('textbox');
    await paperStem.waitFor();
    if ((await paperStem.inputValue()) !== '一次函数 · 第 3 页') throw new Error('Paper stem lost when hidden');
    const windows = (await main.evaluate(() => window.board.getView())).window?.windows;
    for (const kind of ['canvas', 'practice', 'toolbar'])
      if (!windows?.find((item) => item.kind === kind)?.visible) throw new Error(`${kind} not independently visible`);
    await classroom.evaluate(() => window.board.command({ c: 'window.open', kind: 'canvas' }));
    if (app.windows().filter((page) => page.url().endsWith('#canvas')).length !== 1)
      throw new Error('duplicate canvas');
    await canvas.locator('.canvas-window-controls').getByRole('button', { name: '收起', exact: true }).click();
    if (
      !(await main.evaluate(() => window.board.getView())).window?.windows.find((item) => item.kind === 'practice')
        ?.visible
    )
      throw new Error('hiding canvas also hid practice');
    const delivery = await main.evaluate(
      (scope) =>
        window.board.canvasSend(scope, {
          svg: '<svg xmlns="http://www.w3.org/2000/svg" width="160" height="80"><path d="M10 50 L150 10" stroke="black" fill="none"/></svg>',
          width: 160,
          height: 80,
        }),
      started.lesson!.lessonId,
    );
    if (!delivery.ok) throw new Error('cross-window canvas delivery rejected');
    let pending = 1;
    for (let i = 0; i < 100 && pending > 0; i++) {
      pending = (await canvas.evaluate((scope) => window.board.canvasInbox(scope), started.lesson!.lessonId)).length;
      if (pending > 0) await sleep(100);
    }
    if (pending !== 0) throw new Error('canvas delivery never acknowledged');
    await liveEditor.getByRole('button', { name: '保存题目', exact: true }).click();
    await liveEditor.waitFor({ state: 'hidden' });
    await exercisePrep.getByRole('button', { name: '开始练习', exact: true }).click();
    const paperExercise = await waitView(main, (view) => (view.lesson?.items[0]?.submitted ?? 0) >= 1);
    if (paperExercise.lesson!.items[0]?.printedNumber !== 12 || paperExercise.lesson!.items[0]?.figureUrls.length)
      throw new Error('Paper exercise did not preserve its printed number and empty figures');
    await shot(main, '07-collecting');
    await waitView(toolbar, (view) => view.lesson?.items[0]?.status === 'open');
    await assertToolbarStable();
    await shot(toolbar, 'toolbar-06-collecting');
    await waitView(main, (view) => view.lesson?.items[0]?.submitted === STUDENTS);
    await toolbar.getByRole('button', { name: /^收卷/ }).click();
    await waitView(main, (view) => view.lesson?.items[0]?.status === 'closed');
    await main.getByRole('button', { name: '开始讲解', exact: true }).click();
    const result = main.getByRole('region', { name: '本题结果' });
    await result.getByText('已收卷', { exact: true }).waitFor();
    if (await result.getByText('已判定正确率', { exact: true }).count())
      throw new Error('Result exposed accuracy before reveal');
    await shot(main, '08-distribution');
    await toolbar.getByRole('button', { name: /^查看统计/ }).waitFor();
    await assertToolbarStable();
    await shot(toolbar, 'toolbar-07-results');
    await main.getByRole('button', { name: '公布本题答案' }).click();
    await waitView(main, (view) => view.lesson?.items[0]?.status === 'revealed');
    await result.getByText('已公布', { exact: true }).waitFor();
    const hold = main.getByRole('button', { name: '按住看答案和名单', exact: true });
    const privateContent = main.locator('.bottom-dock .hold-content');
    await hold.focus();
    await main.keyboard.down('Space');
    await privateContent.waitFor({ state: 'visible' });
    await main.keyboard.up('Space');
    await privateContent.waitFor({ state: 'hidden' });
    await main.keyboard.down('Space');
    await privateContent.waitFor({ state: 'visible' });
    await main.evaluate(() => window.dispatchEvent(new Event('blur')));
    await privateContent.waitFor({ state: 'hidden' });
    await main.keyboard.up('Space');
    await hold.blur();
    await shot(main, '09-revealed');
    await main.getByRole('button', { name: '返回统计' }).click();

    main = classroom;
    await main.getByRole('button', { name: '更多', exact: true }).click();
    await main.getByRole('button', { name: '抢答' }).first().click();
    await waitView(main, (view) => view.lesson?.buzz?.phase === 'closed', 20_000);
    await shot(main, '10-buzz-winner');
    await main.getByRole('button', { name: '继续' }).click();

    await main.getByRole('button', { name: '点名' }).first().click();
    await main.getByRole('dialog').getByRole('button', { name: '点名', exact: true }).click();
    await waitView(main, (view) => view.lesson?.lastPick != null);
    await shot(main, '11-pick');
    await main.getByRole('button', { name: '关闭' }).click();

    main = practice;
    await practice.getByRole('button', { name: '返回题组', exact: true }).click();
    await exercisePrep.getByRole('button', { name: '新建文件夹', exact: true }).click();
    const folderForm = exercisePrep.getByRole('dialog', { name: '新建文件夹', exact: true });
    await folderForm.getByRole('textbox', { name: '文件夹名称' }).fill('题库练习');
    await folderForm.getByRole('button', { name: '创建', exact: true }).click();
    await waitView(exercisePrep, (view) => view.prepared?.drafts.length === 0);
    await exercisePrep.locator('.prepared-footer').getByRole('button', { name: '从题库添加', exact: true }).click();
    const picker = exercisePrep.getByRole('dialog', { name: '从题库选' });
    if (await picker.getByRole('button', { name: /^(窗口|收起)$/ }).count())
      throw new Error('Bank picker contains window-level controls');
    await picker.getByRole('radio', { name: '九年级' }).click();
    await picker.getByRole('radio', { name: '圆', exact: true }).click();
    await picker.locator('.bank-row').first().click();
    if (!(await picker.getByRole('checkbox').first().isChecked())) throw new Error('题库里的题没勾上');
    await picker.getByRole('button', { name: /放进来/ }).click();
    await picker.waitFor({ state: 'hidden' });
    await waitView(exercisePrep, (view) => view.prepared?.drafts.length === 1);
    if (await exercisePrep.getByRole('dialog').count()) throw new Error('Bank selection forced a second editor');
    await shot(exercisePrep, '12-bank-item');
    await exercisePrep.getByRole('button', { name: '开始练习', exact: true }).click();
    await waitView(main, (view) => view.lesson?.items[1]?.submitted === STUDENTS, 30_000);
    await main.getByRole('button', { name: '收卷' }).click();
    await waitView(main, (view) => view.lesson?.items[1]?.status === 'closed');
    await main.getByRole('button', { name: '开始讲解', exact: true }).click();
    await main.getByRole('button', { name: '公布本题答案' }).click();
    const bankRevealed = await waitView(main, (view) => view.lesson?.items[1]?.status === 'revealed');
    await shot(main, '13-bank-revealed');
    const bankItem = bankRevealed.lesson!.items[1]!;
    if (bankItem.source !== 'bank' || bankItem.evidence !== 'objective') {
      throw new Error(`bank item: source ${bankItem.source}, evidence ${String(bankItem.evidence)}`);
    }
    if (!gateway.tokens.includes('Bearer tok-board-0123456789')) throw new Error('gateway never got the board token');
    await main.getByRole('button', { name: '返回统计' }).click();

    main = classroom;
    await main.getByRole('button', { name: '报告' }).first().click();
    await sleep(500);
    await shot(main, '14-report');
    await main.getByRole('button', { name: '关闭' }).click();

    await main.getByRole('button', { name: '画布' }).first().click();
    main = canvas;
    await main.locator('.excalidraw').waitFor({ timeout: 30_000 });
    const canvasControls = main.locator('.canvas-window-controls');
    if ((await main.locator('.canvas-bar').count()) !== 0) throw new Error('canvas footer bar still exists');
    const drawingToolbar = await main.locator('.shapes-section, .App-top-bar').first().boundingBox();
    const canvasViewport = await main.evaluate(() => ({ width: innerWidth, height: innerHeight }));
    if (drawingToolbar === null || drawingToolbar.y < canvasViewport.height / 2)
      throw new Error('drawing toolbar is not at bottom');
    await canvasControls.getByRole('button', { name: '窗口', exact: true }).click();
    const windowMenu = main.getByRole('dialog', { name: '窗口', exact: true });
    await windowMenu.waitFor();
    await shot(main, 'canvas-window-popover');
    const windowMenuBounds = (await windowMenu.boundingBox())!;
    if (windowMenuBounds.width > 400 || windowMenuBounds.height > 320 || windowMenuBounds.y < canvasViewport.height / 3)
      throw new Error('window menu is not compact and anchored');
    await main.keyboard.press('Escape');
    await windowMenu.waitFor({ state: 'hidden' });
    await canvasTool(main, '函数图');
    await main.locator('input[placeholder^="例如 2x+1"]').fill('x^2 - 2x - 1');
    await main.getByRole('dialog').getByRole('button', { name: '放到画布' }).click();
    await canvasTool(main, '公式');
    await main.locator('input[placeholder^="写 LaTeX"]').fill('x=\\frac{-b\\pm\\sqrt{b^2-4ac}}{2a}');
    await main.locator('img.formula-preview').waitFor({ timeout: 20_000 });
    await main.getByRole('dialog').getByRole('button', { name: '放到画布' }).click();
    await canvasTool(main, '插入题目');
    await shot(main, '15-canvas');
    await app.evaluate(({ BrowserWindow, desktopCapturer, nativeImage, screen, systemPreferences }) => {
      systemPreferences.getMediaAccessStatus = () => 'granted';
      const toolbarWindow = BrowserWindow.getAllWindows().find((window) =>
        window.webContents.getURL().endsWith('#toolbar'),
      )!;
      let firstCapture = true;
      desktopCapturer.getSources = () => {
        if (firstCapture && process.platform === 'darwin' && !toolbarWindow.isResizable()) {
          const bounds = toolbarWindow.getBounds();
          toolbarWindow.setBounds({ ...bounds, y: bounds.y - 32, height: bounds.height + 32 });
        }
        firstCapture = false;
        return Promise.resolve([
          {
            id: 'screen:test:0',
            name: 'Test desktop',
            display_id: String(screen.getPrimaryDisplay().id),
            appIcon: nativeImage.createEmpty(),
            thumbnail: nativeImage.createFromBitmap(Buffer.alloc(1600 * 900 * 4, 200), { width: 1600, height: 900 }),
          },
        ]);
      };
    });
    const nativeToolbar = await app.browserWindow(toolbar);
    const toolbarBounds = () => nativeToolbar.evaluate((window: BrowserWindow) => window.getBounds());
    const toolbarBeforeProjection = await toolbarBounds();
    await shot(toolbar, 'toolbar-before-first-projection');
    await toolbar.getByRole('button', { name: '投到平板', exact: true }).click();
    await waitView(main, (view) => view.lesson?.projecting === true);
    await toolbar.getByRole('button', { name: '停止投屏', exact: true }).waitFor();
    const toolbarOnFirstProjection = await toolbarBounds();
    if (JSON.stringify(toolbarOnFirstProjection) !== JSON.stringify(toolbarBeforeProjection))
      throw new Error(
        `First projection changed the native toolbar bounds: ${JSON.stringify(toolbarOnFirstProjection)}`,
      );
    if (process.platform === 'darwin') {
      const blocked = await nativeToolbar.evaluate((window: BrowserWindow) => {
        const bounds = window.getBounds();
        let prevented = false;
        window.emit(
          'will-resize',
          {
            preventDefault() {
              prevented = true;
            },
          },
          { ...bounds, height: bounds.height + 32 },
          { edge: 'bottom' },
        );
        return prevented;
      });
      if (!blocked) throw new Error('The macOS toolbar allowed a manual resize');
    }
    await checkToolbarDragRegion(toolbar);
    await assertToolbarStable();
    await shot(toolbar, 'toolbar-08-projecting');
    await toolbar.getByRole('button', { name: '折叠', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.toolbar.folded === true);
    await toolbar.getByRole('button', { name: '展开', exact: true }).click();
    await waitView(toolbar, (view) => view.window?.toolbar.folded === false);
    await assertToolbarStable();
    if (JSON.stringify(await toolbarBounds()) !== JSON.stringify(toolbarBeforeProjection))
      throw new Error('Expanding during projection changed the native toolbar bounds');
    await shot(main, '16-canvas-projecting');
    await canvasControls.getByRole('button', { name: '收起', exact: true }).click();
    await waitView(main, (view) => view.lesson?.projecting === true);
    await sleep(1200);
    await classroom.evaluate(() => window.board.command({ c: 'window.open', kind: 'canvas' }));
    await main.getByRole('button', { name: '撤销', exact: true }).waitFor();
    if (await main.getByRole('button', { name: '撤销', exact: true }).isDisabled())
      throw new Error('canvas undo history lost');
    await toolbar.getByRole('button', { name: '停止投屏', exact: true }).click();
    await waitView(main, (view) => view.lesson?.projecting === false);
    if (JSON.stringify(await toolbarBounds()) !== JSON.stringify(toolbarBeforeProjection))
      throw new Error('Stopping projection changed the native toolbar bounds');

    await assertToolbarStable();
    await shot(toolbar, '17-toolbar');
    await toolbar.getByRole('button', { name: '投到平板', exact: true }).click();
    await waitView(toolbar, (view) => view.lesson?.projecting === true);
    if (JSON.stringify(await toolbarBounds()) !== JSON.stringify(toolbarBeforeProjection))
      throw new Error('Restarting projection changed the native toolbar bounds');
    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    await popup.getByRole('button', { name: '下课', exact: true }).click();
    await popup.getByRole('button', { name: '确认下课', exact: true }).click();
    main = classroom;
    await waitView(main, (view) => view.lesson?.ended === true);
    await waitView(main, (view) => view.projection?.displayId === null);
    await shot(main, '18-ended');
    await classroom.getByRole('button', { name: '报告', exact: true }).click();
    await classroom.getByRole('dialog', { name: '本节报告' }).waitFor();
    await shot(classroom, '19-ended-report');
    await classroom.getByRole('button', { name: '关闭', exact: true }).click();
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    await practice.getByRole('button', { name: '返回题组', exact: true }).click();
    await practice.getByRole('button', { name: '重命名', exact: true }).click();
    const rename = practice.getByRole('dialog', { name: '重命名文件夹', exact: true });
    await rename.getByRole('textbox', { name: '文件夹名称' }).fill('下次题库练习');
    await rename.getByRole('button', { name: '保存', exact: true }).click();
    await practice.getByRole('button', { name: '下次题库练习（1）', exact: true }).waitFor();
    await practice.waitForFunction(
      async (lessonId) => {
        const history = await window.board.archiveIndex(0);
        return history.lessons.some((lesson) => lesson.lessonId === lessonId && lesson.endedAt !== null);
      },
      started.lesson!.lessonId,
      { timeout: 15000 },
    );
    await practice.getByRole('button', { name: '查看历史', exact: true }).click();
    await practice
      .getByRole('dialog', { name: '练习历史', exact: true })
      .getByRole('button', { name: /^一次函数（第 2 课时）/ })
      .click();
    await practice.getByRole('heading', { name: '题库练习', exact: true }).waitFor();
    await shot(practice, '20-archived-practice');
    await practice.getByRole('button', { name: '返回题组', exact: true }).click();
    await new Promise<void>((resolveExit) => {
      sim?.once('exit', () => resolveExit());
      setTimeout(resolveExit, 20_000);
    });
    const simLine = simOutputRef.value.split('\n').find((line) => line.startsWith('SIM='));
    console.log(simLine ?? 'SIM line missing');
    console.log(`renderer errors: ${errors.length === 0 ? 'none' : errors.join(' | ')}`);
    const summary = JSON.parse(simLine?.slice(4) ?? '{}') as Record<string, number | undefined>;
    const problems = [
      summary['joined'] === STUDENTS ? null : `joined ${summary['joined']}`,
      summary['ended'] === STUDENTS ? null : `ended ${summary['ended']}`,
      summary['errors'] === 0 ? null : `errors ${summary['errors']}`,
      (summary['sceneImages'] ?? 0) >= STUDENTS * 2 ? null : `sceneImages ${summary['sceneImages']}`,
      errors.length === 0 ? null : 'renderer errors',
    ].filter((problem) => problem !== null);
    if (problems.length > 0) throw new Error(`e2e failed: ${problems.join(', ')}`);
    await classroom.getByRole('textbox', { name: '这节课的名字（可不填）' }).fill('另一节课');
    await classroom.locator('.class-choice').filter({ hasText: '验证班' }).click();
    await waitView(classroom, (view) => view.roster.school === '闭环测试学校' && view.roster.students.length === 1);
    await classroom.getByRole('button', { name: '上课', exact: true }).click();
    await waitView(
      canvas,
      (view) => view.lesson !== null && view.lesson.lessonId !== started.lesson!.lessonId && !view.lesson.ended,
    );
    for (let i = 0; i < 100 && !(await canvas.getByRole('button', { name: '撤销', exact: true }).isDisabled()); i++)
      await sleep(100);
    if (!(await canvas.getByRole('button', { name: '撤销', exact: true }).isDisabled()))
      throw new Error('new lesson inherited previous canvas');
    const stale = await practice.evaluate(
      (scope) => window.board.canvasSend(scope, { svg: '<svg/>', width: 10, height: 10 }),
      started.lesson!.lessonId,
    );
    if (stale.ok) throw new Error('old lesson delivery accepted');
    await classroom.evaluate(() =>
      window.board.command({
        c: 'items.open',
        drafts: [
          {
            kind: 'choice',
            source: 'teacher',
            problemId: 'switch-guard',
            problemType: 'choice',
            stem: '班级切换保护',
            options: [
              { key: 'a', text: '1' },
              { key: 'b', text: '2' },
            ],
            figureUrls: [],
            kp: [],
            difficulty: 2,
            aiGenerated: false,
            key: { kind: 'choice', option: 'a', answerLabel: 'A', keyStatus: 'teacher_confirmed' },
          },
        ],
        allowChange: true,
        timerSeconds: null,
      }),
    );
    const switched = await classroom.evaluate(() =>
      window.board.command({ c: 'class.select', school: '闭环测试学校', grade: 'grade8', className: '验证班' }),
    );
    if (switched.ok) throw new Error('active lesson accepted a class switch');
    await classroom.evaluate(() => window.board.command({ c: 'lesson.end' }));
    if (errors.length > 0) throw new Error(`renderer errors after scope reset: ${errors.join(' | ')}`);
    console.log('independent windows, geometry, draft/undo retention, delivery and lesson isolation: passed');
    console.log('toolbar fixed positions, narrow layout, timer, fold, menu geometry, courseware and collect: passed');
  } catch (error) {
    console.error(`sim output:\n${simOutputRef.value}`);
    console.error(`main process:\n${mainLog.filter((line) => !line.includes('deprecated')).join('')}`);
    const page = app.windows().find((candidate) => !candidate.url().includes('#toolbar'));
    if (page !== undefined) await page.screenshot({ path: join(shots, 'failure.png') });
    throw error;
  } finally {
    gateway.close();
    sim?.kill();
    await app.close();
    rmSync(work, { recursive: true, force: true });
  }
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
