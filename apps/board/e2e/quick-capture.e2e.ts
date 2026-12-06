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
    await page.waitForTimeout(220);
    await page.screenshot({ path: join(shots, `${name}.png`) });
    console.log(name);
  }
  try {
    await app.firstWindow();
    const classroom = await pageFor('classroom');
    const theme = process.env['AICLASS_E2E_THEME'];
    if (theme === 'light' || theme === 'dark')
      await classroom.evaluate((mode) => {
        localStorage.setItem('aiclass.theme.v1', mode);
        window.dispatchEvent(new StorageEvent('storage', { key: 'aiclass.theme.v1', newValue: mode }));
      }, theme);
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const prepared = await pageFor('practice');
    await prepared.evaluate(() => {
      const recorded: string[] = [];
      Object.defineProperty(window, '__quickErrors', { value: recorded });
      window.addEventListener('error', (event) => recorded.push(event.message));
    });
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await prepared.getByRole('button', { name: '截图添加' }).waitFor();
    const normalBounds = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#practice'))!
        .getBounds(),
    );
    await app.evaluate(({ BrowserWindow, desktopCapturer, nativeImage, screen, shell }, forceWindows) => {
      if (forceWindows && process.platform !== 'win32') {
        Object.defineProperty(process, 'platform', { value: 'win32' });
        process.getSystemVersion = () => '10.0.26100';
      }
      Reflect.set(globalThis, '__captureAccess', 'granted');
      Reflect.set(globalThis, '__settingsUrls', []);
      shell.openExternal = (url) => {
        (Reflect.get(globalThis, '__settingsUrls') as string[]).push(url);
        return Promise.resolve();
      };
      Reflect.set(globalThis, '__captureCalls', 0);
      Reflect.set(globalThis, '__captureHides', 0);
      const hide: (this: InstanceType<typeof BrowserWindow>) => void = Reflect.get(BrowserWindow.prototype, 'hide');
      BrowserWindow.prototype.hide = function () {
        if (this.webContents.getURL().endsWith('#capture'))
          Reflect.set(globalThis, '__captureHides', Number(Reflect.get(globalThis, '__captureHides')) + 1);
        return hide.call(this);
      };
      desktopCapturer.getSources = () => {
        if (process.platform !== 'win32') throw new Error('Mac region capture used whole-screen fallback');
        Reflect.set(globalThis, '__captureCalls', Number(Reflect.get(globalThis, '__captureCalls')) + 1);
        if (Reflect.get(globalThis, '__captureFail')) return Promise.reject(new Error('Synthetic source unavailable'));
        const data = Buffer.alloc(1600 * 900 * 4);
        for (let i = 0; i < data.length; i += 4) {
          data[i] = 40;
          data[i + 1] = 160;
          data[i + 2] = 210;
          data[i + 3] = 255;
        }
        return new Promise((resolve) =>
          setTimeout(
            () =>
              resolve(
                screen.getAllDisplays().map((display) => ({
                  id: `screen:${display.id}:0`,
                  name: 'Synthetic Windows screen',
                  display_id: String(display.id),
                  appIcon: nativeImage.createEmpty(),
                  thumbnail: nativeImage.createFromBitmap(data, { width: 1600, height: 900 }),
                })),
              ),
            Number(Reflect.get(globalThis, '__captureDelay') ?? 150),
          ),
        );
      };
      const child = process.getBuiltinModule('child_process');
      Reflect.set(
        child,
        'execFile',
        (
          file: string,
          args: string[],
          _options: unknown,
          callback: (error: null, out: Buffer | string, err: Buffer | string) => void,
        ) => {
          if (process.platform === 'win32') throw new Error('Windows used the Mac capture helper');
          if (!file.endsWith('/native/screen-capture')) throw new Error('Unexpected capture helper');
          if (args[0] === '--request-access')
            return callback(null, `${String(Reflect.get(globalThis, '__captureAccess'))}\n`, '');
          if (Number(args[1]) !== process.pid) throw new Error('Native capture does not exclude the board process');
          Reflect.set(globalThis, '__captureCalls', Number(Reflect.get(globalThis, '__captureCalls')) + 1);
          const x = Number(args[2]),
            y = Number(args[3]),
            w = Number(args[4]),
            h = Number(args[5]);
          const width = Math.min(1600, Math.ceil((x + w) * 16)) - Math.floor(x * 16);
          const height = Math.min(900, Math.ceil((y + h) * 9)) - Math.floor(y * 9);
          const data = Buffer.alloc(width * height * 4);
          for (let i = 0; i < data.length; i += 4) {
            data[i] = 40;
            data[i + 1] = 160;
            data[i + 2] = 210;
            data[i + 3] = 255;
          }
          if (Reflect.get(globalThis, '__captureFail')) {
            setTimeout(
              () =>
                callback(
                  new Error('fixture failed') as never,
                  Buffer.alloc(0),
                  Buffer.from('Synthetic source unavailable'),
                ),
              150,
            );
            return undefined;
          }
          const png = nativeImage.createFromBitmap(data, { width, height }).toPNG();
          setTimeout(
            () => callback(null, png, Buffer.alloc(0)),
            Number(Reflect.get(globalThis, '__captureDelay') ?? 150),
          );
          return undefined;
        },
      );
    }, process.env['AICLASS_E2E_CAPTURE_PLATFORM'] === 'win32');
    await prepared.getByRole('button', { name: '截图添加' }).click();
    await prepared.getByRole('button', { name: '截图', exact: true }).click();
    const capture = await pageFor('capture');
    const editorPage = await pageFor('capture-editor');
    const timings: { editorMs?: number; imageMs?: number } = {};
    await capture.getByRole('region', { name: '截图加题' }).waitFor();
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')))) !== 0)
      throw new Error('Captured before selecting a region');
    if (await capture.locator('.quick-capture-source img').count())
      throw new Error('Selection uses a frozen screenshot');
    const transparent = await capture.evaluate(() =>
      [document.documentElement, document.body, document.querySelector('.quick-capture')!].every(
        (element) => getComputedStyle(element).backgroundColor === 'rgba(0, 0, 0, 0)',
      ),
    );
    if (!transparent) throw new Error('Selection layer hides the live desktop');
    const mask = await capture
      .locator('.quick-capture-shade')
      .evaluate((element) => getComputedStyle(element).backgroundColor);
    const maskAlpha = await capture.locator('.quick-capture-shade').evaluate((element) => {
      const canvas = document.createElement('canvas');
      canvas.width = canvas.height = 1;
      const context = canvas.getContext('2d')!;
      context.fillStyle = getComputedStyle(element).backgroundColor;
      context.fillRect(0, 0, 1, 1);
      return context.getImageData(0, 0, 1, 1).data[3]! / 255;
    });
    if (!(maskAlpha > 0 && maskAlpha < 1)) throw new Error(`Missing translucent desktop mask: ${mask}`);
    if (await capture.locator('.quick-capture header').count()) throw new Error('Capture actions remain at the top');
    if (
      (await capture.locator('.quick-capture-dock').getByRole('button', { name: '取消截题', exact: true }).count()) !==
      1
    )
      throw new Error('Cancel is not in the bottom dock');
    const dock = capture.locator('.quick-capture-dock');
    const redundant = dock.getByRole('button', { name: /继续截题|收起备题|保存备题/ });
    if ((await redundant.count()) || (await dock.getByRole('button', { name: /查看题组|开始练习/ }).count()))
      throw new Error('Empty capture shows actions for saved questions');
    const painted = await capture.screenshot({ omitBackground: true, path: join(shots, '00-mask-before-pointer.png') });
    const alpha = await app.evaluate(({ nativeImage }, bytes) => {
      const img = nativeImage.createFromBuffer(Buffer.from(bytes));
      const { width, height } = img.getSize();
      return img.toBitmap()[(Math.floor(height / 2) * width + Math.floor(width / 2)) * 4 + 3]!;
    }, Array.from(painted));
    if (alpha < 80 || alpha > 220) throw new Error(`Mask not painted before pointer down: ${alpha}`);
    const frozen = await capture.evaluate(() => window.board.getView());
    const full = await app.evaluate(({ BrowserWindow, screen }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#capture'))!;
      return { actual: window.getBounds(), expected: screen.getDisplayMatching(window.getBounds()).bounds };
    });
    if (JSON.stringify(full.actual) !== JSON.stringify(full.expected))
      throw new Error('Capture does not cover the source display');
    const image = capture.locator('.quick-capture-source .capture-desktop');
    await image.waitFor();
    async function select(x = 0.15, y = 0.2, width = 0.4, height = 0.4, waitImage = true) {
      const hidesBefore = await app.evaluate(() => Number(Reflect.get(globalThis, '__captureHides')));
      const bounds = (await image.boundingBox())!;
      await capture.mouse.move(bounds.x + bounds.width * x, bounds.y + bounds.height * y);
      await capture.mouse.down();
      await capture.mouse.move(bounds.x + bounds.width * (x + width), bounds.y + bounds.height * (y + height), {
        steps: 12,
      });
      const releasedAt = Date.now();
      await capture.mouse.up();
      if (
        !(await capture.locator('.quick-capture-shade').isVisible()) ||
        !(await capture.locator('.ReactCrop__crop-selection').isVisible())
      )
        throw new Error('Selection or mask vanished on release');
      await editorPage.getByRole('dialog', { name: /^(设置题目|同图多题)$/ }).waitFor();
      if (process.env['AICLASS_E2E_HEADED'] === '1') {
        for (let attempt = 0; attempt < 100; attempt++) {
          if (
            await app.evaluate(({ BrowserWindow }) =>
              BrowserWindow.getAllWindows()
                .find((window) => window.webContents.getURL().endsWith('#capture-editor'))!
                .isVisible(),
            )
          )
            break;
          if (attempt === 99) throw new Error('Native answer window did not become visible');
          await editorPage.waitForTimeout(10);
        }
      }
      if (waitImage) await editorPage.locator('img[data-file-url]').waitFor();
      if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__captureHides')))) !== hidesBefore)
        throw new Error('Native selection window was hidden during capture');
      return releasedAt;
    }
    async function assertEditorFits() {
      for (let sample = 0; sample < 9; sample++) {
        const geometry = await app.evaluate(({ BrowserWindow, screen }) => {
          const window = BrowserWindow.getAllWindows().find((window) =>
            window.webContents.getURL().endsWith('#capture-editor'),
          )!;
          const bounds = window.getBounds();
          const work = screen.getDisplayMatching(bounds).workArea;
          return { bounds, work, shadow: window.hasShadow() };
        });
        const { bounds: panel, work: safe } = geometry;
        if (
          !geometry.shadow ||
          panel.x < safe.x ||
          panel.y < safe.y ||
          panel.x + panel.width > safe.x + safe.width ||
          panel.y + panel.height > safe.y + safe.height
        )
          throw new Error(`Native editor exceeds safe area at sample ${sample}: ${JSON.stringify(geometry)}`);
        if (
          await editorPage
            .locator('.quick-capture-editor')
            .evaluate((element) => getComputedStyle(element).boxShadow !== 'none')
        )
          throw new Error('Capture editor still paints a CSS shadow');
        await capture.waitForTimeout(25);
      }
    }
    await app.evaluate(() => Reflect.set(globalThis, '__captureDelay', 1500));
    const releasedAt = await select(0.15, 0.2, 0.4, 0.4, false);
    timings.editorMs = Date.now() - releasedAt;
    if (timings.editorMs >= 1000 || (await editorPage.locator('img').count()))
      throw new Error(`Editor waited for the slow image: ${JSON.stringify(timings)}`);
    await dock.waitFor({ state: 'hidden' });
    await editorPage.getByRole('radio', { name: 'A', exact: true }).click();
    if (!(await editorPage.getByRole('button', { name: '添加并继续' }).isDisabled()))
      throw new Error('Unpersisted image can be added');
    await editorPage.locator('img[data-file-url]').waitFor();
    timings.imageMs = Date.now() - releasedAt;
    await app.evaluate(() => Reflect.set(globalThis, '__captureDelay', 150));
    writeFileSync(join(shots, 'latency.json'), JSON.stringify(timings, null, 2));
    await assertEditorFits();
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')))) !== 1)
      throw new Error('Region release did not capture exactly once');
    await shot(editorPage, '01-region-editor');
    const editor = editorPage.getByRole('dialog', { name: '设置题目', exact: true });
    await editor.getByRole('radio', { name: 'B', exact: true }).click();
    await editor.getByRole('radio', { name: 'A', exact: true }).click();
    const cropUrl = await editor.locator('img').getAttribute('data-file-url');
    const cropped = await editor.locator('img').evaluate(async (element) => {
      const image = element as HTMLImageElement;
      await image.decode();
      return { width: image.naturalWidth, height: image.naturalHeight };
    });
    const editorLayout = await editor.evaluate((dialog) => {
      const image = dialog.querySelector('.item-editor-preview .shot-preview')!.getBoundingClientRect();
      const fields = dialog.querySelector('[data-slot="toggle-group"]')!.getBoundingClientRect();
      const actions = [...dialog.querySelectorAll('.quick-capture-editor-actions button')].map((button) => ({
        box: button.getBoundingClientRect(),
        radius: getComputedStyle(button).borderBottomRightRadius,
        libraryDefault: button.getAttribute('data-size') === 'default',
      }));
      return {
        previewLeft:
          !!dialog.querySelector('.quick-capture-editor-body .item-editor-preview .shot-preview') &&
          image.left < fields.left,
        previewContained:
          image.left >= dialog.getBoundingClientRect().left && image.right <= dialog.getBoundingClientRect().right,
        sameRow: actions.length === 2 && Math.abs(actions[0]!.box.y - actions[1]!.box.y) <= 1,
        sameRadius: actions[0]?.radius === actions[1]?.radius,
        sameSize:
          actions.length === 2 &&
          actions.every((action) => action.libraryDefault) &&
          Math.abs(actions[0]!.box.height - actions[1]!.box.height) <= 1,
      };
    });
    if (
      !editorLayout.previewLeft ||
      !editorLayout.previewContained ||
      !editorLayout.sameRow ||
      !editorLayout.sameRadius ||
      !editorLayout.sameSize
    )
      throw new Error(`Capture editor layout inconsistent: ${JSON.stringify(editorLayout)}`);
    await editor.getByText('只看分布', { exact: true }).scrollIntoViewIfNeeded();
    const footerGeometry = await editor.evaluate((dialog) => {
      const body = dialog.querySelector('.quick-capture-editor-body')!;
      const action = dialog.querySelector('.quick-capture-editor-actions')!;
      const lastField = [...body.querySelectorAll('[data-slot="field"]')].at(-1)!;
      const panel = dialog.getBoundingClientRect();
      const content = body.getBoundingClientRect();
      const footer = action.getBoundingClientRect();
      const field = lastField.getBoundingClientRect();
      const confirm = action.lastElementChild!.getBoundingClientRect();
      return {
        clear: field.bottom <= content.bottom + 1 && content.bottom <= footer.top + 1,
        overflowX: getComputedStyle(body).overflowX,
        fits: body.scrollWidth <= body.clientWidth,
        left: content.left - panel.left,
        right: panel.right - confirm.right,
        bottom: panel.bottom - confirm.bottom,
      };
    });
    if (
      !footerGeometry.clear ||
      footerGeometry.overflowX === 'hidden' ||
      !footerGeometry.fits ||
      Math.abs(footerGeometry.left - footerGeometry.bottom) > 1 ||
      Math.abs(footerGeometry.right - footerGeometry.bottom) > 1
    )
      throw new Error(`Capture footer overlaps content or has uneven padding: ${JSON.stringify(footerGeometry)}`);
    const selectionVisible = await editor.getByRole('radio', { name: 'A', exact: true }).evaluate((selected) => {
      const other = selected.parentElement!.querySelector('[data-state="off"]')!;
      return (
        selected.getAttribute('aria-checked') === 'true' &&
        getComputedStyle(selected).backgroundColor !== getComputedStyle(other).backgroundColor
      );
    });
    if (!selectionVisible) throw new Error('Selected answer is visually indistinguishable');
    if (Math.abs(cropped.width - 640) > 4 || Math.abs(cropped.height - 360) > 4)
      throw new Error(`Wrong crop size ${JSON.stringify(cropped)}`);
    await editor.getByRole('button', { name: '添加并继续' }).click();
    await capture.getByRole('button', { name: '查看题组（1）' }).waitFor();
    await app.evaluate(() => Reflect.set(globalThis, '__captureDelay', 1500));
    await select(0.1, 0.1, 0.2, 0.2, false);
    const cancelledEditor = (await capture.evaluate(() => window.board.getView())).captureEditor!.at;
    await editor.getByRole('button', { name: '取消', exact: true }).click();
    await editor.waitFor({ state: 'hidden' });
    const lateSize = await editorPage.evaluate(
      (at) => window.board.command({ c: 'capture.editor.size', at, width: innerWidth, height: 1000 }),
      cancelledEditor,
    );
    if (lateSize.ok) throw new Error('Closed editor accepted a stale size message');
    await app.evaluate(() => Reflect.set(globalThis, '__captureDelay', 150));
    await select();
    const newEditor = (await capture.evaluate(() => window.board.getView())).captureEditor!.at;
    await editor.getByRole('radio', { name: 'C', exact: true }).click();
    await editorPage.waitForTimeout(1600);
    if (
      newEditor === cancelledEditor ||
      (await capture.evaluate(() => window.board.getView())).captureEditor?.at !== newEditor ||
      !(await editor.getByRole('radio', { name: 'C', exact: true }).isChecked())
    )
      throw new Error('Cancelled capture replaced or closed the next editor');
    await editor.getByRole('button', { name: '取消', exact: true }).click();
    await editor.waitFor({ state: 'hidden' });
    await app.evaluate(() => Reflect.set(globalThis, '__captureFail', true));
    await select(0.1, 0.1, 0.2, 0.2, false);
    await editor.getByRole('alert').waitFor();
    if (await editor.getByRole('button', { name: '添加并继续' }).count())
      throw new Error('Failed image still offers saving');
    await editor.getByRole('button', { name: '重新框选', exact: true }).click();
    await editor.waitFor({ state: 'hidden' });
    await app.evaluate(() => Reflect.set(globalThis, '__captureFail', false));
    const stale = await capture.evaluate(
      (source) =>
        window.board.cropCapture({ ...source, at: source.at - 1 }, { x: 0, y: 0, width: 50, height: 50 }).then(
          () => false,
          () => true,
        ),
      frozen.lastCapture!,
    );
    if (!stale) throw new Error('Stale screenshot accepted');
    await capture.locator('.ReactCrop__crop-selection').waitFor({ state: 'hidden' });
    await image.waitFor();
    await dock.getByRole('button', { name: '退出截题', exact: true }).waitFor();
    if (await redundant.count()) throw new Error('Saved question shows redundant actions');
    await shot(capture, '09-ready-to-select-again');
    const savedRevision = (await capture.evaluate(() => window.board.getView())).preparation!.folders[0]!.revision;
    await dock.getByRole('button', { name: '退出截题', exact: true }).click();
    await dock.waitFor({ state: 'hidden' });
    await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
    await prepared.getByRole('button', { name: '截图', exact: true }).click();
    await dock.getByRole('button', { name: '查看题组（1）' }).waitFor();
    if ((await capture.evaluate(() => window.board.getView())).preparation!.folders[0]!.revision !== savedRevision)
      throw new Error('Exiting capture rewrote saved questions');
    await select();
    await editor.getByRole('button', { name: '取消', exact: true }).click();
    await capture.getByRole('button', { name: '查看题组（1）' }).click();
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await prepared.getByRole('button', { name: '编辑第 1 题' }).click();
    const edit = prepared.getByRole('dialog', { name: '编辑备课题目' });
    await edit.getByRole('radio', { name: 'B', exact: true }).click();
    await edit.getByRole('button', { name: '保存题目', exact: true }).click();
    await edit.waitFor({ state: 'hidden' });
    await prepared.getByRole('button', { name: '移除第 1 题' }).click();
    await prepared.getByRole('button', { name: '撤销移除' }).click();
    await prepared.getByRole('button', { name: '编辑第 1 题' }).waitFor();
    await shot(prepared, '02-review');
    await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
    await prepared.getByRole('button', { name: '截图', exact: true }).click();
    await capture.getByRole('region', { name: '截图加题' }).waitFor();
    const before = await capture.evaluate(() => window.board.getView());
    if (before.lesson!.items.length) throw new Error('Question published before start');
    if (await dock.getByRole('button', { name: /开始练习/ }).count())
      throw new Error('Capture still exposes a second start action');
    await dock.getByRole('button', { name: '查看题组（1）', exact: true }).click();
    await dock.waitFor({ state: 'hidden' });
    await prepared.getByRole('button', { name: '练习设置', exact: true }).click();
    const settings = prepared.getByRole('dialog', { name: '练习设置', exact: true });
    await settings.getByRole('radio', { name: '30 秒', exact: true }).click();
    await shot(prepared, '10-publish-settings');
    await settings.getByRole('button', { name: '取消', exact: true }).click();
    await prepared.getByRole('button', { name: '练习设置', exact: true }).click();
    if (!(await settings.getByRole('radio', { name: '不限时', exact: true }).isChecked()))
      throw new Error('Abandoned settings leaked into the next attempt');
    await settings.getByRole('radio', { name: '30 秒', exact: true }).click();
    await settings.getByRole('button', { name: '保存设置', exact: true }).click();
    await settings.waitFor({ state: 'hidden' });
    await prepared.getByRole('button', { name: '开始练习', exact: true }).click();
    await prepared.getByText('作答中', { exact: true }).waitFor();
    const after = await capture.evaluate(() => window.board.getView());
    if (after.lesson?.items.length !== 1 || after.lesson.items[0]?.source !== 'screenshot')
      throw new Error('Cropped question did not publish');
    if (after.prepared?.timerSeconds !== 30 || after.lesson.items[0].timerEndsAt === null)
      throw new Error('Publishing ignored the selected time limit');
    const figure = await app.evaluate(
      ({ nativeImage }, bytes) => {
        const image = nativeImage.createFromBuffer(Buffer.from(bytes));
        const bitmap = image.toBitmap();
        if (bitmap[0] !== 40 || bitmap[1] !== 160 || bitmap[2] !== 210) throw new Error('Crop pixel content changed');
        return image.getSize();
      },
      [...readFileSync(`${root}${cropUrl}`)],
    );
    if (figure.width !== cropped.width || figure.height !== cropped.height)
      throw new Error('Crop file differs from preview');
    const restoredBounds = await app.evaluate(({ BrowserWindow }) =>
      BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#practice'))!
        .getBounds(),
    );
    if (JSON.stringify(restoredBounds) !== JSON.stringify(normalBounds))
      throw new Error('Window geometry not restored');
    if (await prepared.getByRole('button', { name: /截图添加|开始练习/ }).count())
      throw new Error('Live progress exposes library or start controls');
    await prepared.getByRole('button', { name: '收卷', exact: true }).click();
    await prepared.getByRole('button', { name: '返回题组', exact: true }).click();
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await prepared.getByRole('button', { name: '删除文件夹', exact: true }).click();
    await prepared.getByRole('button', { name: '删除', exact: true }).click();
    await prepared.getByRole('button', { name: '截图添加' }).click();
    await prepared.getByRole('button', { name: '截图', exact: true }).click();
    await image.waitFor();
    await select(0.7, 0.7, 0.25, 0.25);
    const edge = editorPage.getByRole('dialog', { name: '设置题目', exact: true });
    await capture.waitForTimeout(200);
    const edgeBounds = (await editorPage.locator('.quick-capture-editor').boundingBox())!;
    const viewport = await editorPage.evaluate(() => ({ width: innerWidth, height: innerHeight }));
    if (
      edgeBounds.x < 0 ||
      edgeBounds.y < 0 ||
      edgeBounds.x + edgeBounds.width > viewport.width ||
      edgeBounds.y + edgeBounds.height > viewport.height
    )
      throw new Error(`Editor overflows near screen edge: ${JSON.stringify({ edgeBounds, viewport })}`);
    await shot(editorPage, '04-edge-editor');
    await edge.getByRole('radio', { name: 'A', exact: true }).click();
    await edge.getByRole('button', { name: '添加并继续' }).click();
    await edge.waitFor({ state: 'hidden' });
    for (const region of [
      [0.005, 0.005, 0.99, 0.98],
      [0.005, 0.005, 0.2, 0.2],
      [0.79, 0.005, 0.2, 0.2],
      [0.005, 0.78, 0.2, 0.2],
      [0.79, 0.78, 0.2, 0.2],
    ] as const) {
      await select(...region);
      await assertEditorFits();
      await shot(editorPage, `edge-${region[0]}-${region[1]}-${region[2]}`);
      await edge.getByRole('button', { name: '取消', exact: true }).click();
      await edge.waitFor({ state: 'hidden' });
    }
    for (let index = 1; index < 9; index++) {
      await select();
      await edge.getByRole('radio', { name: 'A', exact: true }).click();
      await edge.getByRole('button', { name: '添加并继续' }).click();
      await edge.waitFor({ state: 'hidden' });
    }
    await capture.getByRole('button', { name: '查看题组（9）' }).waitFor();
    if (await redundant.count()) throw new Error('Extra capture action returned after multiple questions');
    await capture.getByRole('button', { name: '查看题组（9）' }).click();
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await prepared.getByRole('button', { name: '删除文件夹', exact: true }).click();
    const deletion = prepared.getByRole('dialog');
    await deletion.getByRole('button', { name: '取消', exact: true }).click();
    if ((await prepared.evaluate(() => window.board.getView())).prepared?.drafts.length !== 9)
      throw new Error('Cancelled deletion lost questions');
    await prepared.getByRole('button', { name: '删除文件夹', exact: true }).click();
    await prepared.getByRole('button', { name: '删除', exact: true }).click();
    if ((await capture.evaluate(() => window.board.getView())).lesson!.items.length !== 1)
      throw new Error('Preparation modified live exercises');
    const displays = await app.evaluate(({ screen }) => screen.getAllDisplays());
    await app.evaluate(({ screen }, originals) => {
      screen.getAllDisplays = () =>
        originals.map((display) => ({
          ...display,
          bounds: { ...display.bounds, width: 900, height: 480 },
          workArea: { ...display.workArea, width: 900, height: 480 },
        }));
    }, displays);
    await prepared.getByRole('button', { name: '截图添加' }).click();
    await prepared.getByRole('button', { name: '截图', exact: true }).click();
    await capture.getByRole('region', { name: '截图加题' }).waitFor();
    await image.waitFor();
    await select(0.7, 0.7, 0.25, 0.25);
    await assertEditorFits();
    await edge.getByRole('radio', { name: 'B', exact: true }).click();
    const addSmall = (await edge.getByRole('button', { name: '添加并继续' }).boundingBox())!;
    if (addSmall.y < 0 || addSmall.y + addSmall.height > 480 || addSmall.x + addSmall.width > 900)
      throw new Error('Small screen hides editor action');
    await shot(editorPage, '05-small-editor');
    await edge.getByRole('button', { name: '取消', exact: true }).click();
    await edge.waitFor({ state: 'hidden' });
    await select(0.005, 0.005, 0.99, 0.98);
    await assertEditorFits();
    await edge.getByRole('radio', { name: 'B', exact: true }).click();
    await shot(editorPage, '07-small-fullscreen-selection');
    const largeAction = (await edge.getByRole('button', { name: '添加并继续' }).boundingBox())!;
    if (largeAction.y + largeAction.height > (await editorPage.evaluate(() => innerHeight)))
      throw new Error('Large selection action leaves native editor');
    await edge.getByRole('button', { name: '添加并继续' }).click();
    await edge.waitFor({ state: 'hidden' });
    await capture.getByRole('button', { name: '查看题组（1）' }).click();
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await prepared.getByRole('button', { name: '编辑第 1 题' }).click();
    await prepared.getByRole('dialog', { name: '编辑备课题目' }).waitFor();
    await shot(prepared, '08-common-review-editor');
    await prepared
      .getByRole('dialog', { name: '编辑备课题目' })
      .getByRole('button', { name: '取消', exact: true })
      .click();
    await app.evaluate(({ screen }, originals) => {
      screen.getAllDisplays = () => originals;
    }, displays);
    await prepared.getByRole('button', { name: '编辑第 1 题', exact: true }).click();
    const stem = prepared.locator('textarea[placeholder="题干（截屏题可以不写）"]');
    await stem.fill('保留这道题的题干与答案');
    await prepared
      .getByRole('radiogroup', { name: '答案', exact: true })
      .getByRole('radio', { name: 'C', exact: true })
      .click();
    await prepared.getByRole('button', { name: '重截', exact: true }).click();
    await image.waitFor();
    if (await capture.getByRole('button', { name: '查看题组（0）' }).count())
      throw new Error('Image replacement entered batch capture');
    await image.waitFor();
    const replacementBounds = (await image.boundingBox())!;
    await capture.mouse.move(replacementBounds.width * 0.2, replacementBounds.height * 0.25);
    await capture.mouse.down();
    await capture.mouse.move(replacementBounds.width * 0.5, replacementBounds.height * 0.5, { steps: 10 });
    await capture.mouse.up();
    await image.waitFor({ state: 'hidden' });
    await stem.waitFor();
    if ((await stem.inputValue()) !== '保留这道题的题干与答案') throw new Error('Capture erased draft');
    if ((await prepared.evaluate(() => window.board.getView())).window?.activeTool !== 'practice')
      throw new Error('Image replacement returned to a different window');
    if (
      !(await prepared
        .getByRole('radiogroup', { name: '答案', exact: true })
        .getByRole('radio', { name: 'C', exact: true })
        .isChecked())
    )
      throw new Error('Capture erased answer');
    const replacement = prepared.locator('.shot-preview');
    const replacementSize = await replacement.evaluate(async (element) => {
      const img = element as HTMLImageElement;
      await img.decode();
      return { width: img.naturalWidth, height: img.naturalHeight };
    });
    if (Math.abs(replacementSize.width - 480) > 4 || Math.abs(replacementSize.height - 225) > 4)
      throw new Error(`Editor received whole screen: ${JSON.stringify(replacementSize)}`);
    const previousUrl = await replacement.getAttribute('data-file-url');
    await shot(prepared, '06-direct-editor-capture');
    const capturesBeforeCancel = await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')));
    await prepared.getByRole('button', { name: '重截', exact: true }).click();
    await image.waitFor();
    await capture.keyboard.press('Escape');
    await image.waitFor({ state: 'hidden' });
    await replacement.waitFor();
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')))) !== capturesBeforeCancel)
      throw new Error('Cancel captured the screen');
    if ((await replacement.getAttribute('data-file-url')) !== previousUrl)
      throw new Error('Cancel replaced existing image');
    if ((await prepared.evaluate(() => window.board.getView())).lastCapture !== null)
      throw new Error('Cancel retained capture session');
    await prepared.getByRole('button', { name: '重截', exact: true }).click();
    await image.waitFor();
    const cancelled = await capture.evaluate(() => window.board.getView());
    await app.evaluate(({ BrowserWindow }) => {
      BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#capture'))!
        .close();
    });
    await image.waitFor({ state: 'hidden' });
    const lateReady = await capture.evaluate(
      (at) => window.board.command({ c: 'capture.ready', at }),
      cancelled.lastCapture!.at,
    );
    if (
      lateReady.ok ||
      (await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')))) !== capturesBeforeCancel
    )
      throw new Error('Closing native selection window captured or reopened it');
    if (await app.evaluate(() => process.platform === 'darwin')) {
      await app.evaluate(() => {
        Reflect.set(globalThis, '__captureAccess', 'denied');
      });
      const assertOpensSettings = async (page: Page, button: string) => {
        const before = await app.evaluate(() => (Reflect.get(globalThis, '__settingsUrls') as string[]).length);
        await page.getByRole('button', { name: button, exact: true }).click();
        let urls: string[] = [];
        for (let tries = 0; tries < 100; tries++) {
          urls = await app.evaluate(() => Reflect.get(globalThis, '__settingsUrls') as string[]);
          if (urls.length > before) break;
          await page.waitForTimeout(20);
        }
        if (
          urls.length !== before + 1 ||
          urls.at(-1) !== 'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'
        )
          throw new Error('Permission denial did not open the expected macOS Settings pane');
        if ((await page.evaluate(() => window.board.getView())).lastCapture !== null)
          throw new Error('Permission denial opened a capture session');
      };
      await assertOpensSettings(prepared, '重截');
      if ((await replacement.getAttribute('data-file-url')) !== previousUrl)
        throw new Error('Permission denial replaced an existing image');
      await prepared.keyboard.press('Escape');
      await prepared.getByRole('dialog').waitFor({ state: 'hidden' });
      await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
      await assertOpensSettings(prepared, '截图');
      await app.evaluate(() => {
        Reflect.set(globalThis, '__captureAccess', 'granted');
      });
      await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
      await prepared.getByRole('button', { name: '截图', exact: true }).click();
      await image.waitFor();
      await capture.keyboard.press('Escape');
      await image.waitFor({ state: 'hidden' });
      if ((await app.evaluate(() => (Reflect.get(globalThis, '__settingsUrls') as string[]).length)) !== 2)
        throw new Error('Authorized capture opened System Settings');
      console.log('macOS authorization, System Settings handoff, and retry: passed');
    }
    await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
    await prepared.getByRole('button', { name: '同图多题', exact: true }).click();
    await image.waitFor();
    const captureCount = await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')));
    await select();
    const batch = editorPage.getByRole('dialog', { name: '同图多题', exact: true });
    await batch.getByRole('img', { name: '共用截图', exact: true }).waitFor();
    await batch.getByRole('textbox', { name: '题号', exact: true }).fill('3、5');
    await batch.getByRole('textbox', { name: '按题号顺序填写答案', exact: true }).fill('A C');
    await shot(editorPage, '11-batch-answers');
    await batch.getByRole('button', { name: '添加 2 题并继续', exact: true }).click();
    await batch.waitFor({ state: 'hidden' });
    if ((await app.evaluate(() => Number(Reflect.get(globalThis, '__captureCalls')))) !== captureCount + 1)
      throw new Error('A single batch used more than one captured region');
    const added = (await capture.evaluate(() => window.board.getView())).prepared!.drafts.slice(-2);
    if (
      added.length !== 2 ||
      added[0]!.printedNumber !== 3 ||
      added[1]!.printedNumber !== 5 ||
      added[0]!.figureUrls.length !== 1 ||
      added[0]!.figureUrls[0] !== added[1]!.figureUrls[0] ||
      added[0]!.key.answerLabel !== 'A' ||
      added[1]!.key.answerLabel !== 'C'
    )
      throw new Error('Batch draft did not preserve numbering, individual answers, and shared image');
    await capture.keyboard.press('Escape');
    await prepared.keyboard.press('Escape');
    await prepared.evaluate(() => window.board.command({ c: 'lesson.end' }));
    const browserErrors = await prepared.evaluate(() => Reflect.get(window, '__quickErrors') as string[]);
    if (errors.length || browserErrors.length) throw new Error([...errors, ...browserErrors].join('\n'));
    await shot(prepared, '03-published');
    console.log(
      'screen capture, real crop, cancel, recapture, edit, undo, delayed publish and geometry restoration: passed',
    );
  } catch (error) {
    console.error(error);
    for (const page of app.windows())
      if (['#practice', '#capture-editor', '#capture'].some((role) => page.url().endsWith(role)))
        await page
          .screenshot({ path: join(shots, `failure-${page.url().split('#')[1]}.png`), timeout: 5000 })
          .catch((error: unknown) => {
            console.error('Failure screenshot unavailable:', error);
          });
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
