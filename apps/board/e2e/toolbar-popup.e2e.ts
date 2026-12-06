import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { type Page } from 'playwright-core';
import { launchBoard } from './launch-board';

async function main(): Promise<void> {
  const root = mkdtempSync(join(tmpdir(), 'aiclass-popup-fit-'));
  const output = resolve(process.argv[2] ?? '/tmp/aiclass-toolbar-popup-fit');
  mkdirSync(output, { recursive: true });
  const app = await launchBoard({
    args: ['.', `--user-data-dir=${join(root, 'browser')}`],
    cwd: resolve(import.meta.dirname, '..'),
    env: {
      ...process.env,
      AICLASS_HEADLESS: '1',
      AICLASS_DATA_DIR: root,
      AICLASS_HUB_HOST: '127.0.0.1',
      AICLASS_HUB_PORT: '0',
    },
  });
  const errors: string[] = [];
  const observe = (page: Page) => page.on('pageerror', (error) => errors.push(String(error)));
  app.windows().forEach(observe);
  app.on('window', observe);
  const pageFor = async (kind: string): Promise<Page> => {
    for (let attempt = 0; attempt < 150; attempt++) {
      const page = app.windows().find((page) => page.url().endsWith(`#${kind}`));
      if (page) {
        await page.waitForLoadState();
        return page;
      }
      await new Promise((done) => setTimeout(done, 50));
    }
    throw new Error(`Missing ${kind}`);
  };
  const bounds = () =>
    app.evaluate(({ BrowserWindow }) => ({
      toolbar: BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#toolbar'))!
        .getBounds(),
      popup: BrowserWindow.getAllWindows()
        .find((window) => window.webContents.getURL().endsWith('#toolbar-panel'))!
        .getBounds(),
    }));
  const fit = async (popup: Page, scroll = false) => {
    await popup.waitForFunction((scroll) => {
      const dialog = document.querySelector('.toolbar-popup-sheet');
      const body = dialog?.querySelector('.sheet-body');
      return (
        dialog &&
        body &&
        Math.abs(dialog.getBoundingClientRect().height - innerHeight) <= 1 &&
        (scroll || body.scrollHeight <= body.clientHeight + 1) &&
        document.getAnimations().every((animation) => animation.playState !== 'running')
      );
    }, scroll);
    const footerFits = await popup.locator('.sheet-footer').evaluate((footer) =>
      [...footer.querySelectorAll('button')].every((button) => {
        const box = button.getBoundingClientRect();
        return box.top >= 0 && box.bottom <= innerHeight + 1 && box.left >= 0 && box.right <= innerWidth + 1;
      }),
    );
    if (!footerFits) throw new Error('Footer actions clipped');
  };
  try {
    const toolbar = await pageFor('toolbar');
    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    const popup = await pageFor('toolbar-panel');
    await fit(popup);
    const normal = await bounds();
    if (normal.toolbar.y - normal.popup.y - normal.popup.height !== 4)
      throw new Error(`Popup does not follow the native toolbar bounds: ${JSON.stringify(normal)}`);
    await popup.screenshot({ path: join(output, '01-more.png') });

    const more = toolbar.getByRole('button', { name: '更多', exact: true });
    if ((await popup.getByRole('radio', { name: '横向' }).getAttribute('aria-checked')) !== 'true')
      throw new Error('Horizontal is not selected by default');
    await popup.getByRole('radio', { name: '竖向' }).click();
    await toolbar.waitForFunction(
      () =>
        document.querySelector('.toolbar-shell')?.getAttribute('data-orientation') === 'vertical' &&
        innerHeight > innerWidth,
    );
    await toolbar.waitForFunction(() => {
      const rows = [...document.querySelectorAll('.toolbar-tools .toolbar-tool')].map((button) =>
        button.getBoundingClientRect(),
      );
      return (
        rows.length > 1 && rows.every((row, i) => i === 0 || (row.x === rows[0]!.x && row.top >= rows[i - 1]!.bottom))
      );
    });
    await toolbar.screenshot({ path: join(output, '06-vertical.png') });
    await more.click();
    await popup.getByRole('radio', { name: '竖向', checked: true }).waitFor();
    await fit(popup);
    const vertical = await bounds();
    if (vertical.toolbar.x - vertical.popup.x - vertical.popup.width !== 4)
      throw new Error(`Vertical popup did not open beside the bar: ${JSON.stringify(vertical)}`);
    await popup.screenshot({ path: join(output, '07-vertical-more.png') });
    await popup.keyboard.press('Escape');

    const slots = toolbar.locator('.toolbar-slot');
    const first = (await slots.nth(0).boundingBox())!;
    const second = (await slots.nth(1).boundingBox())!;
    const firstId = await slots.nth(0).getAttribute('data-tool-slot');
    const secondId = await slots.nth(1).getAttribute('data-tool-slot');
    await toolbar.mouse.move(first.x + first.width / 2, first.y + first.height / 2);
    await toolbar.mouse.down();
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    await toolbar.mouse.move(second.x + second.width / 2, second.y + second.height / 2, { steps: 8 });
    await toolbar.mouse.up();
    await toolbar.waitForFunction(
      (id) => document.querySelector('.toolbar-slot')?.getAttribute('data-tool-slot') === id,
      secondId,
    );
    await toolbar.waitForFunction(() =>
      document.getAnimations().every((animation) => animation.playState !== 'running'),
    );
    await slots.nth(0).getByRole('button').focus();
    await toolbar.keyboard.press('Space');
    await toolbar.locator('.toolbar-slot[data-dragging="true"]').waitFor();
    await toolbar.locator('.toolbar-drag-preview').waitFor();
    await new Promise((done) => setTimeout(done, 100));
    await toolbar.keyboard.press('ArrowDown');
    await toolbar.getByText('第 2 个位置', { exact: true }).waitFor({ state: 'attached' });
    await toolbar.keyboard.press('Space');
    await toolbar.waitForFunction(
      (id) => document.querySelector('.toolbar-slot')?.getAttribute('data-tool-slot') === id,
      firstId,
    );
    await toolbar.waitForFunction(() =>
      document.getAnimations().every((animation) => animation.playState !== 'running'),
    );
    await toolbar.getByRole('button', { name: '折叠', exact: true }).click();
    await toolbar.getByRole('button', { name: '展开', exact: true }).waitFor();
    await toolbar.waitForFunction(() => document.querySelector('.toolbar-folded') && innerHeight <= 96);
    await toolbar.getByRole('button', { name: '展开', exact: true }).click();
    await toolbar.waitForFunction(() => !document.querySelector('.toolbar-folded') && innerHeight > innerWidth);
    await more.click();
    await popup.getByRole('radio', { name: '横向' }).click();
    await toolbar.waitForFunction(
      () =>
        document.querySelector('.toolbar-shell')?.getAttribute('data-orientation') === 'horizontal' &&
        innerWidth > innerHeight,
    );
    if (JSON.stringify((await bounds()).toolbar) !== JSON.stringify(normal.toolbar))
      throw new Error('Switching back did not restore the horizontal location');
    await more.click();
    await fit(popup);

    await popup.getByRole('button', { name: '退出应用', exact: true }).click();
    await popup.getByRole('button', { name: '下课并退出', exact: true }).waitFor();
    await fit(popup);
    const confirm = await bounds();
    if (
      confirm.popup.height >= normal.popup.height ||
      JSON.stringify(confirm.toolbar) !== JSON.stringify(normal.toolbar)
    )
      throw new Error('Confirmation did not shrink independently');
    await popup.screenshot({ path: join(output, '02-confirm.png') });
    await popup.keyboard.press('Escape');
    await toolbar.waitForFunction(
      () => document.querySelector('[data-tool-id="more"]')?.getAttribute('aria-expanded') === 'false',
    );
    await toolbar.getByRole('button', { name: '更多', exact: true }).click();
    await popup.getByRole('button', { name: '画布与练习并排', exact: true }).waitFor();
    await fit(popup);

    await app.evaluate(({ screen }) => {
      const original = screen.getAllDisplays();
      Reflect.set(globalThis, '__popupDisplays', original);
      const extra = Array.from({ length: 4 }, (_, index) => ({
        ...original[0]!,
        id: 1_000_000 + index,
        label: `课堂扩展显示器 ${index + 1}`,
      }));
      screen.getAllDisplays = () => [...original, ...extra];
      screen.emit('display-added', {}, extra[0]);
    });
    await popup.getByRole('button', { name: '课堂扩展显示器 4', exact: true }).waitFor();
    await fit(popup);
    const expanded = await bounds();
    if (expanded.popup.height <= normal.popup.height) throw new Error('New content did not increase popup height');
    await popup.screenshot({ path: join(output, '03-more-content.png') });
    await app.evaluate(({ screen }) => {
      screen.getAllDisplays = () =>
        Reflect.get(globalThis, '__popupDisplays') as ReturnType<typeof screen.getAllDisplays>;
      screen.emit('display-removed', {}, {});
    });
    await popup.getByRole('button', { name: '课堂扩展显示器 4', exact: true }).waitFor({ state: 'hidden' });
    await fit(popup);
    const restored = await bounds();
    if (Math.abs(restored.popup.height - normal.popup.height) > 1) throw new Error('Removed content left blank height');

    await app.evaluate(({ screen }) => {
      const original = Reflect.get(globalThis, '__popupDisplays') as ReturnType<typeof screen.getAllDisplays>;
      const display = {
        ...original[0]!,
        bounds: { x: 0, y: 0, width: 360, height: 300 },
        workArea: { x: 0, y: 0, width: 360, height: 300 },
      };
      screen.getAllDisplays = () => [display];
      screen.emit('display-metrics-changed', {}, display, ['workArea']);
    });
    await popup.waitForFunction(() => innerWidth <= 360 && innerHeight <= 300);
    await fit(popup, true);
    const small = await bounds();
    await popup.screenshot({ path: join(output, '04-small-screen.png') });
    await app.evaluate(({ BrowserWindow }) => {
      const toolbar = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#toolbar'))!;
      toolbar.setBounds({ ...toolbar.getBounds(), x: 0, y: 0 });
    });
    await fit(popup, true);
    const flipped = await bounds();
    if (flipped.popup.y !== flipped.toolbar.y + flipped.toolbar.height + 4)
      throw new Error(`Top-edge popup did not flip below visible bar: ${JSON.stringify(flipped)}`);
    await popup.screenshot({ path: join(output, '05-flipped.png') });
    await popup.keyboard.press('Escape');
    const late = await popup.evaluate(() =>
      window.board.command({ c: 'window.panel.size', panel: 'more', width: innerWidth, height: 400 }),
    );
    if (late.ok) throw new Error('Closed popup accepted delayed measurement');

    await more.click();
    await popup.getByRole('radio', { name: '竖向' }).click();
    const tools = toolbar.getByRole('group', { name: '工具条按钮' });
    await toolbar.waitForFunction(() => {
      const tools = document.querySelector('.toolbar-tools')!;
      return (
        document.querySelector('.toolbar-shell')?.getAttribute('data-orientation') === 'vertical' &&
        innerHeight === 300 &&
        tools.scrollHeight > tools.clientHeight
      );
    });
    await tools.hover();
    await toolbar.mouse.wheel(0, 400);
    await toolbar.waitForFunction(() => {
      const tools = document.querySelector('.toolbar-tools')!;
      const fold = tools.querySelector('[data-tool-id="fold"]')!.getBoundingClientRect();
      return tools.scrollTop > 0 && fold.bottom <= tools.getBoundingClientRect().bottom;
    });
    await toolbar.screenshot({ path: join(output, '08-vertical-short-screen.png') });
    await toolbar.getByRole('button', { name: '折叠', exact: true }).click();
    await toolbar.getByRole('button', { name: '展开', exact: true }).waitFor();

    if (errors.length) throw new Error(errors.join('\n'));
    writeFileSync(
      join(output, 'geometry.json'),
      JSON.stringify({ normal, confirm, expanded, restored, small, flipped }, null, 2),
    );
    console.log(
      'Orientation, mouse and keyboard sorting, fold, short-screen scrolling, popup sizing and placement: passed',
    );
  } catch (error) {
    for (const page of app.windows()) {
      const kind = page.url().split('#')[1];
      if (kind === 'toolbar' || kind === 'toolbar-panel')
        await page.screenshot({ path: join(output, `failure-${kind}.png`), timeout: 5000 }).catch(() => {});
    }
    console.error(await bounds().catch(() => null));
    throw error;
  } finally {
    await app.close();
    rmSync(root, { recursive: true, force: true });
  }
}
void main().catch((error: unknown) => {
  console.error(error);
  process.exitCode = 1;
});
