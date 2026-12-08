import { type Page } from 'playwright-core';
import { launchBoard } from './launch-board';
import { mkdtempSync, mkdirSync, rmSync, readFileSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

async function main() {
  const root = mkdtempSync(join(tmpdir(), 'aiclass-quick-'));
  const shots = resolve(process.argv[2] ?? '../../artifacts/quick-capture-e2e');
  mkdirSync(shots, { recursive: true });
  const app = await launchBoard({
    args: ['.', `--user-data-dir=${join(root, 'browser')}`],
    cwd: resolve(import.meta.dirname, '..'),
    env: {
      ...process.env,
      AICLASS_HEADLESS: process.env['AICLASS_E2E_HEADED'] === '1' ? '0' : '1',
      AICLASS_DATA_DIR: root,
      AICLASS_HUB_HOST: '127.0.0.1',
      AICLASS_HUB_PORT: '0',
    },
  });
  const errors: string[] = [];
  app.on('window', (page) => page.on('pageerror', (error) => errors.push(String(error))));
  async function pageFor(kind: string): Promise<Page> {
    for (let i = 0; i < 150; i++) {
      const page = app
        .windows()
        .find((page) =>
          kind === 'classroom'
            ? !page.url().includes('#') && page.url().startsWith(process.env['ELECTRON_RENDERER_URL'] ?? 'app://')
            : page.url().endsWith(`#${kind}`),
        );
      if (page) {
        await page.waitForLoadState();
        page.setDefaultTimeout(15000);
        return page;
      }
      await new Promise((resolveWait) => setTimeout(resolveWait, 100));
    }
    throw new Error(`No ${kind} window`);
  }
  async function shot(page: Page, name: string) {
    await page.waitForTimeout(150);
    await page.screenshot({ path: join(shots, `${name}.png`) });
    console.log(name);
  }
  try {
    await app.firstWindow();
    const classroom = await pageFor('classroom');
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const prepared = await pageFor('practice');
    await prepared.evaluate(() => {
      const recorded: string[] = [];
      Object.defineProperty(window, '__quickErrors', { value: recorded });
      window.addEventListener('error', (event) => recorded.push(event.message));
    });
    if (await prepared.getByRole('button', { name: '编辑题目', exact: true }).count())
      throw new Error('Obsolete edit-mode toggle still exists');
    if (await prepared.getByRole('button', { name: '使用线下教案', exact: true }).count())
      throw new Error('Obsolete paper button still exists in practice window');
    const footerSingleRow = await prepared.locator('.prepared-footer').evaluate((footer) => {
      const nav = footer.querySelector('nav')!.getBoundingClientRect();
      const hide = footer.querySelector('[aria-label="收起"]')!.getBoundingClientRect();
      return Math.abs(nav.top + nav.height / 2 - (hide.top + hide.height / 2)) <= 2;
    });
    if (!footerSingleRow) throw new Error('Practice footer actions are not centered on the single bottom row');
    await shot(prepared, '00-practice-single-row-footer');
    const footerCaptureBtn = prepared
      .locator('.prepared-footer')
      .getByRole('button', { name: '截图加题', exact: true });
    await footerCaptureBtn.waitFor();
    const normalBounds = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#practice'))!
        .getBounds(),
    );
    await app.evaluate(
      ({ BrowserWindow, desktopCapturer, nativeImage, screen, shell, systemPreferences }, forceWindows) => {
        if (forceWindows && process.platform !== 'win32') {
          Object.defineProperty(process, 'platform', { value: 'win32' });
          process.getSystemVersion = () => '10.0.26100';
        }
        Reflect.set(globalThis, '__captureAccess', 'granted');
        Reflect.set(globalThis, '__settingsUrls', []);
        systemPreferences.getMediaAccessStatus = () => String(Reflect.get(globalThis, '__captureAccess')) as never;
        shell.openExternal = (url) => {
          (Reflect.get(globalThis, '__settingsUrls') as string[]).push(url);
          return Promise.resolve();
        };
        Reflect.set(globalThis, '__frameCalls', 0);
        Reflect.set(globalThis, '__captureHides', 0);
        const hide: (this: InstanceType<typeof BrowserWindow>) => void = Reflect.get(BrowserWindow.prototype, 'hide');
        BrowserWindow.prototype.hide = function () {
          if (this.webContents.getURL().endsWith('#capture'))
            Reflect.set(globalThis, '__captureHides', Number(Reflect.get(globalThis, '__captureHides')) + 1);
          return hide.call(this);
        };
        const data = Buffer.alloc(1600 * 900 * 4);
        for (let i = 0; i < data.length; i += 4) {
          data[i] = 40;
          data[i + 1] = 160;
          data[i + 2] = 210;
          data[i + 3] = 255;
        }
        desktopCapturer.getSources = () => {
          if (process.platform !== 'win32') throw new Error('Mac capture used Windows desktopCapturer');
          Reflect.set(globalThis, '__frameCalls', Number(Reflect.get(globalThis, '__frameCalls')) + 1);
          if (Reflect.get(globalThis, '__captureFail'))
            return Promise.reject(new Error('Synthetic source unavailable'));
          const thumbnail = nativeImage.createFromBitmap(data, { width: 1600, height: 900 });
          return Promise.resolve(
            screen.getAllDisplays().map((display) => ({
              id: `screen:${display.id}:0`,
              name: 'Synthetic Windows screen',
              display_id: String(display.id),
              appIcon: nativeImage.createEmpty(),
              thumbnail,
            })),
          );
        };
        const child = process.getBuiltinModule('child_process');
        const realSpawn = child.spawn;
        Reflect.set(child, 'spawn', (...spawnArgs: Parameters<typeof realSpawn>) => {
          if (Array.isArray(spawnArgs[1]) && spawnArgs[1][0] === '--daemon')
            return realSpawn('__aiclass_e2e_no_daemon__', []);
          return realSpawn(...spawnArgs);
        });
        Reflect.set(
          child,
          'execFile',
          (
            file: string,
            args: string[],
            _options: unknown,
            callback: (error: Error | null, out: Buffer | string, err: Buffer | string) => void,
          ) => {
            if (process.platform === 'win32') throw new Error('Windows used the Mac capture helper');
            if (!file.endsWith('/native/screen-capture')) throw new Error('Unexpected capture helper');
            if (args[0] === '--request-access')
              return callback(null, `${String(Reflect.get(globalThis, '__captureAccess'))}\n`, '');
            if (args[0] === '--frame') {
              if (Number(args[2]) !== process.pid) throw new Error('Native frame capture does not exclude board PID');
              Reflect.set(globalThis, '__frameCalls', Number(Reflect.get(globalThis, '__frameCalls')) + 1);
              if (Reflect.get(globalThis, '__captureFail')) {
                callback(new Error('fixture failed'), Buffer.alloc(0), Buffer.from('Synthetic source unavailable'));
                return undefined;
              }
              callback(
                null,
                nativeImage.createFromBitmap(data, { width: 1600, height: 900 }).toJPEG(94),
                Buffer.alloc(0),
              );
              return undefined;
            }
            callback(null, nativeImage.createFromBitmap(data, { width: 1600, height: 900 }).toPNG(), Buffer.alloc(0));
            return undefined;
          },
        );
      },
      process.env['AICLASS_E2E_CAPTURE_PLATFORM'] === 'win32',
    );

    await footerCaptureBtn.click();
    const capture = await pageFor('capture');
    await capture.getByRole('region', { name: '截图加题' }).waitFor();
    await capture.locator('.capture-frame-img').waitFor();
    await capture.waitForFunction(() => {
      const img = document.querySelector<HTMLImageElement>('.capture-frame-img');
      return Boolean(img && img.complete && img.naturalWidth === 1600 && img.naturalHeight === 900);
    });
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__frameCalls')))) !== 1)
      throw new Error('Entering capture did not pre-capture exactly one frozen frame');

    const desktop = capture.locator('.capture-desktop');
    async function select(x = 0.15, y = 0.2, width = 0.4, height = 0.4) {
      const bounds = (await desktop.boundingBox())!;
      await capture.mouse.move(bounds.x + bounds.width * x, bounds.y + bounds.height * y);
      await capture.mouse.down();
      await capture.mouse.move(bounds.x + bounds.width * (x + width), bounds.y + bounds.height * (y + height), {
        steps: 8,
      });
      const releasedAt = Date.now();
      await capture.mouse.up();
      const dialog = capture.getByRole('dialog', { name: /^(设置题目|同图多题)$/ });
      await dialog.waitFor();
      const elapsed = Date.now() - releasedAt;
      return { dialog, elapsed };
    }

    const first = await select(0.15, 0.2, 0.4, 0.4);
    writeFileSync(join(shots, 'latency.json'), JSON.stringify({ releaseToEditorMs: first.elapsed }, null, 2));
    if (first.elapsed > 300) throw new Error(`Frozen-frame editor was too slow: ${first.elapsed}ms`);
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__frameCalls')))) !== 1)
      throw new Error('Dragging and releasing triggered extra native captures');

    const canvasDims = await first.dialog.locator('canvas').evaluate((el) => {
      const canvas = el as HTMLCanvasElement;
      return { width: canvas.width, height: canvas.height };
    });
    if (Math.abs(canvasDims.width - 640) > 8 || Math.abs(canvasDims.height - 360) > 8)
      throw new Error(`Unexpected instant crop size: ${JSON.stringify(canvasDims)}`);

    await first.dialog.getByRole('radio', { name: 'A', exact: true }).click();
    const footerSameRow = await first.dialog.evaluate((dialog) => {
      const mode = dialog.querySelector('[role="radiogroup"][aria-label="截题模式"]')!.getBoundingClientRect();
      const confirm = dialog.querySelector('.quick-capture-editor-actions button:last-child')!.getBoundingClientRect();
      return Math.abs(mode.top + mode.height / 2 - (confirm.top + confirm.height / 2)) <= 2;
    });
    if (!footerSameRow) throw new Error('Mode switcher is not aligned on the same bottom row as confirm actions');
    await shot(capture, '01-instant-crop-editor');
    await first.dialog.getByRole('button', { name: '添加并继续', exact: true }).click();
    await first.dialog.waitFor({ state: 'hidden' });
    await capture.getByRole('button', { name: '查看题组（1）', exact: true }).waitFor();

    const wideLower = await select(0.1, 0.56, 0.8, 0.2);
    const choiceBox = (await wideLower.dialog.boundingBox())!;
    const choiceSide = await wideLower.dialog.getAttribute('data-anchor-side');
    await wideLower.dialog.getByRole('radio', { name: '主观题', exact: true }).click();
    await shot(capture, '01b-subjective-no-jump');
    const subjectiveBox = (await wideLower.dialog.boundingBox())!;
    const subjectiveSide = await wideLower.dialog.getAttribute('data-anchor-side');
    if (
      choiceSide !== subjectiveSide ||
      Math.abs(choiceBox.y - subjectiveBox.y) > 4 ||
      Math.abs(choiceBox.y + choiceBox.height - (subjectiveBox.y + subjectiveBox.height)) > 4
    )
      throw new Error(
        `Popup jumped when switching to subjective: ${JSON.stringify({ choiceSide, subjectiveSide, choiceBox, subjectiveBox })}`,
      );
    await wideLower.dialog.getByRole('button', { name: '重选', exact: true }).click();
    await wideLower.dialog.waitFor({ state: 'hidden' });

    const batchSelect = await select(0.2, 0.2, 0.35, 0.35);
    await batchSelect.dialog.getByRole('radio', { name: '同图多题', exact: true }).click();
    const batchDialog = capture.getByRole('dialog', { name: '同图多题', exact: true });
    if (await batchDialog.locator('input[type="text"], textarea').count())
      throw new Error('Batch picker still requires keyboard text input');
    const unifiedLayout = await batchDialog.evaluate((dialog) => {
      const editor = dialog.querySelector('.item-editor.is-compact');
      const preview = editor?.querySelector('.item-editor-preview')?.getBoundingClientRect();
      const settings = editor?.querySelector('.item-editor-settings')?.getBoundingClientRect();
      return Boolean(preview && settings && preview.right <= settings.left + 2);
    });
    if (!unifiedLayout) throw new Error('Batch mode is not using the same left-right layout as single mode');
    await batchDialog
      .getByRole('radiogroup', { name: '第 2 题答案', exact: true })
      .getByRole('radio', { name: 'A', exact: true })
      .click();
    await batchDialog
      .getByRole('radiogroup', { name: '第 3 题答案', exact: true })
      .getByRole('radio', { name: 'C', exact: true })
      .click();
    await shot(capture, '02-inline-batch-toggle');
    await batchDialog.getByRole('button', { name: '添加 2 题并继续', exact: true }).click();
    await batchDialog.waitFor({ state: 'hidden' });
    await capture.getByRole('button', { name: '查看题组（3）', exact: true }).waitFor();

    await capture.getByRole('button', { name: '翻页', exact: true }).click();
    await capture.getByRole('button', { name: '继续截屏', exact: true }).waitFor();
    const pausedBounds = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#capture'))!
        .getBounds(),
    );
    if (pausedBounds.height > 200) throw new Error(`Paused capture did not shrink: ${JSON.stringify(pausedBounds)}`);
    await capture.getByRole('button', { name: '继续截屏', exact: true }).click();
    await capture.locator('.capture-frame-img').waitFor();
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__frameCalls')))) !== 2)
      throw new Error('Resuming after page turn did not capture a fresh frame');

    await capture.getByRole('button', { name: '查看题组（3）', exact: true }).click();
    await prepared.getByRole('article', { name: '第 1 题', exact: true }).waitFor();
    await prepared.locator('.prepared-footer').getByRole('button', { name: '无题练习', exact: true }).click();
    const paperDialog = prepared.getByRole('dialog', { name: '无题练习', exact: true });
    if (await paperDialog.locator('input[type="text"], textarea').count())
      throw new Error('Paper picker still requires keyboard text input');
    await paperDialog
      .getByRole('radiogroup', { name: '第 4 题答案', exact: true })
      .getByRole('radio', { name: 'D', exact: true })
      .click();
    await shot(prepared, '03-paper-picker-outside');
    await paperDialog.getByRole('button', { name: '添加 1 题', exact: true }).click();
    await paperDialog.waitFor({ state: 'hidden' });
    await prepared.getByRole('article', { name: '第 4 题', exact: true }).waitFor();
    const firstImg = prepared.getByRole('article', { name: '第 1 题', exact: true }).locator('img');
    await firstImg.waitFor();
    const cropUrl = await firstImg.getAttribute('data-file-url');
    if (!cropUrl || !cropUrl.startsWith('/files/')) throw new Error(`Missing stored file URL: ${String(cropUrl)}`);
    const decoded = await firstImg.evaluate(async (el) => {
      const img = el as HTMLImageElement;
      await img.decode();
      return { width: img.naturalWidth, height: img.naturalHeight, src: img.currentSrc };
    });
    if (decoded.width < 100 || decoded.height < 100 || decoded.src.startsWith('data:'))
      throw new Error(`Expected direct app:// image, got: ${JSON.stringify(decoded)}`);

    const savedBytes = readFileSync(`${root}${cropUrl}`);
    if (savedBytes.length === 0) throw new Error('Cropped image file was not flushed to disk');

    await prepared.getByRole('button', { name: '编辑第 1 题', exact: true }).click();
    const edit = prepared.getByRole('dialog', { name: '编辑备课题目' });
    await edit.getByRole('radio', { name: 'B', exact: true }).click();
    await edit.getByRole('button', { name: '保存题目', exact: true }).click();
    await edit.waitFor({ state: 'hidden' });

    await prepared.getByRole('button', { name: '移除第 1 题', exact: true }).click();
    await prepared.getByRole('button', { name: '撤销移除', exact: true }).click();
    await prepared.getByRole('button', { name: '编辑第 1 题', exact: true }).waitFor();

    await prepared.getByRole('button', { name: '开始练习', exact: true }).click();
    await prepared.getByText('作答中', { exact: true }).waitFor();

    const restoredBounds = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#practice'))!
        .getBounds(),
    );
    if (JSON.stringify(restoredBounds) !== JSON.stringify(normalBounds))
      throw new Error('Window geometry not restored');

    if (await app.evaluate(() => process.platform === 'darwin')) {
      await prepared.getByRole('button', { name: '收卷', exact: true }).click();
      await prepared.getByRole('button', { name: '返回题组', exact: true }).click();
      await app.evaluate(() => Reflect.set(globalThis, '__captureAccess', 'denied'));
      await footerCaptureBtn.click();
      for (let tries = 0; tries < 50; tries++) {
        const urls = await app.evaluate(() => Reflect.get(globalThis, '__settingsUrls') as string[]);
        if (urls.length > 0) break;
        await prepared.waitForTimeout(20);
      }
      const urls = await app.evaluate(() => Reflect.get(globalThis, '__settingsUrls') as string[]);
      if (urls.at(-1) !== 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture')
        throw new Error('Permission denial did not open System Settings');
    }

    const toolbar = await pageFor('toolbar');
    await shot(toolbar, '04a-toolbar-split');
    const verifyQuizModule = async (
      toolId: 'quiz' | 'interactive',
      heading: string,
      shotName: string,
    ): Promise<void> => {
      await toolbar.locator(`[data-tool-id="${toolId}"]`).click();
      let page: Page | undefined;
      for (let i = 0; i < 150; i++) {
        page = app.windows().find((candidate) => candidate.url().includes(`/quiz-demo/index.html?module=${toolId}`));
        if (page) break;
        await new Promise((resolveWait) => setTimeout(resolveWait, 100));
      }
      if (!page) throw new Error(`No ${toolId} window`);
      await page.waitForLoadState();
      const pageErrors: string[] = [];
      page.on('pageerror', (error) => pageErrors.push(error.message));
      await page.getByRole('heading', { level: 1, name: heading }).waitFor();
      if (await page.getByRole('tablist', { name: '模块' }).count())
        throw new Error(`${toolId} still renders duplicate inner module switcher`);
      const bg = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
      if (bg !== 'rgb(238, 242, 248)') throw new Error(`${toolId} styles not loaded: ${bg}`);
      await shot(page, shotName);
      await page.getByRole('button', { name: '关闭', exact: true }).click();
      await page.waitForTimeout(100);
      const hidden = await app.evaluate(({ BrowserWindow }, expected) => {
        const win = BrowserWindow.getAllWindows().find((w) =>
          w.webContents.getURL().includes(`/quiz-demo/index.html?module=${expected}`),
        );
        return win ? !win.isVisible() : false;
      }, toolId);
      if (!hidden) throw new Error(`${toolId} close button did not hide window`);
      if (pageErrors.length) throw new Error(`${toolId} errors: ${pageErrors.join('\n')}`);
    };
    await app.evaluate(() => Reflect.set(globalThis, '__captureAccess', 'granted'));
    await verifyQuizModule('quiz', '随堂测练', '04b-quiz-demo-list');

    await toolbar.locator('[data-tool-id="interactive"]').click();
    let interactivePage: Page | undefined;
    for (let i = 0; i < 150; i++) {
      interactivePage = app
        .windows()
        .find((candidate) => candidate.url().includes('/quiz-demo/index.html?module=interactive'));
      if (interactivePage) break;
      await new Promise((resolveWait) => setTimeout(resolveWait, 100));
    }
    if (!interactivePage) throw new Error('No interactive window');
    await interactivePage.waitForLoadState();
    const interactiveErrors: string[] = [];
    interactivePage.on('pageerror', (error) => interactiveErrors.push(error.message));
    await interactivePage.getByRole('heading', { level: 1, name: '互动答题' }).waitFor();
    if (await interactivePage.getByRole('tablist', { name: '模块' }).count())
      throw new Error('interactive still renders duplicate inner module switcher');

    if (await interactivePage.getByRole('button', { name: /新建互动答题/ }).count())
      throw new Error('Obsolete top-right create button still exists in interactive page');
    const bottomBar = interactivePage.locator('header');
    const bottomCapture = bottomBar.getByRole('button', { name: '截图加题', exact: true });
    const bottomPaper = bottomBar.getByRole('button', { name: '无题练习', exact: true });
    await bottomCapture.waitFor();
    await bottomPaper.waitFor();
    await shot(interactivePage, '04c-interactive-bottom-actions');

    const countBeforePaper = (await prepared.evaluate(() => window.board.getView())).prepared?.drafts.length ?? 0;
    await bottomPaper.click();
    const interactivePaper = interactivePage.getByRole('dialog', { name: '无题练习' });
    await interactivePaper.waitFor();
    await interactivePaper
      .getByRole('radiogroup', { name: `第 ${countBeforePaper + 1} 题答案`, exact: true })
      .getByRole('radio', { name: 'B', exact: true })
      .click();
    await shot(interactivePage, '04d-interactive-paper');
    await interactivePaper.getByRole('button', { name: '添加 1 题', exact: true }).click();
    await interactivePaper.waitFor({ state: 'hidden' });
    const countAfterPaper = (await prepared.evaluate(() => window.board.getView())).prepared?.drafts.length ?? 0;
    if (countAfterPaper !== countBeforePaper + 1)
      throw new Error(`Paper exercise from interactive did not persist: ${countBeforePaper} -> ${countAfterPaper}`);

    await bottomCapture.click();
    await capture.locator('.capture-frame-img').waitFor();
    await capture.getByRole('button', { name: '退出截题', exact: true }).click();
    await interactivePage.getByRole('heading', { level: 1, name: '互动答题' }).waitFor();

    await interactivePage.getByRole('button', { name: '关闭', exact: true }).click();
    await interactivePage.waitForTimeout(100);
    const interactiveHidden = await app.evaluate(({ BrowserWindow }) => {
      const win = BrowserWindow.getAllWindows().find((w) =>
        w.webContents.getURL().includes('/quiz-demo/index.html?module=interactive'),
      );
      return win ? !win.isVisible() : false;
    });
    if (!interactiveHidden) throw new Error('interactive close button did not hide window');
    if (interactiveErrors.length) throw new Error(`interactive errors: ${interactiveErrors.join('\n')}`);

    const browserErrors = await prepared.evaluate(() => Reflect.get(window, '__quickErrors') as string[]);
    if (errors.length || browserErrors.length) throw new Error([...errors, ...browserErrors].join('\n'));
    console.log(
      'frozen-frame instant capture, inline single/batch switch, page-turn resume, direct app:// image & editless practice: passed',
    );
  } catch (error) {
    console.error(error);
    for (const page of app.windows())
      if (['#practice', '#capture'].some((role) => page.url().endsWith(role)))
        await page
          .screenshot({ path: join(shots, `failure-${page.url().split('#')[1]}.png`), timeout: 5000 })
          .catch(() => {});
    process.exitCode = 1;
  } finally {
    await app.close();
    rmSync(root, { recursive: true, force: true });
  }
}
void main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
