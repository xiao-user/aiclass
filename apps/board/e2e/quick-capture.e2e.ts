import { type Page } from 'playwright-core';
import { launchBoard } from './launch-board';
import { mkdtempSync, mkdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { defaultDailyPracticeName } from '../src/shared/prepared';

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
        .find((p) =>
          kind === 'classroom'
            ? !p.url().includes('#') && p.url().startsWith(process.env['ELECTRON_RENDERER_URL'] ?? 'app://')
            : p.url().endsWith(`#${kind}`),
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
    await page.waitForTimeout(120);
    await page.screenshot({ path: join(shots, `${name}.png`) });
    console.log(name);
  }

  try {
    await app.firstWindow();
    const toolbar = await pageFor('toolbar');

    await app.evaluate(({ desktopCapturer, nativeImage, screen, systemPreferences }, forceWindows) => {
      if (forceWindows && process.platform !== 'win32') {
        Object.defineProperty(process, 'platform', { value: 'win32' });
        process.getSystemVersion = () => '10.0.26100';
      }
      systemPreferences.getMediaAccessStatus = () => 'granted';
      const data = Buffer.alloc(1600 * 900 * 4);
      for (let i = 0; i < data.length; i += 4) {
        data[i] = 40;
        data[i + 1] = 160;
        data[i + 2] = 210;
        data[i + 3] = 255;
      }
      desktopCapturer.getSources = () => {
        const thumbnail = nativeImage.createFromBitmap(data, { width: 1600, height: 900 });
        return Promise.resolve(
          screen.getAllDisplays().map((display) => ({
            id: `screen:${display.id}:0`,
            name: 'Synthetic screen',
            display_id: String(display.id),
            appIcon: nativeImage.createEmpty(),
            thumbnail,
          })),
        );
      };
      const cp = process.getBuiltinModule('child_process');
      const realSpawn = cp.spawn;
      Reflect.set(cp, 'spawn', (...spawnArgs: Parameters<typeof realSpawn>) => {
        if (Array.isArray(spawnArgs[1]) && spawnArgs[1][0] === '--daemon') {
          return realSpawn('__aiclass_e2e_no_daemon__', []);
        }
        return realSpawn(...spawnArgs);
      });
      Reflect.set(
        cp,
        'execFile',
        (
          _file: string,
          args: string[],
          _options: unknown,
          callback: (error: null, out: Buffer | string, err: Buffer | string) => void,
        ) => {
          if (args[0] === '--request-access') return callback(null, 'granted\n', '');
          if (args[0] === '--frame') {
            const jpg = nativeImage.createFromBitmap(data, { width: 1600, height: 900 }).toJPEG(92);
            setTimeout(() => callback(null, jpg, Buffer.alloc(0)), 15);
            return;
          }
          const png = nativeImage.createFromBitmap(data, { width: 400, height: 240 }).toPNG();
          setTimeout(() => callback(null, png, Buffer.alloc(0)), 25);
        },
      );
    }, process.env['AICLASS_E2E_CAPTURE_PLATFORM'] === 'win32');

    await toolbar.getByRole('button', { name: '互动答题', exact: true }).click();
    const interactive = await pageFor('interactive');
    await interactive.getByRole('heading', { level: 1, name: '互动答题' }).waitFor();
    if (await interactive.getByRole('button', { name: '使用线下教案', exact: true }).count())
      throw new Error('Obsolete paper label still exists');

    await shot(interactive, '01-interactive-list');

    const dailyName = defaultDailyPracticeName('interactive', '数学');
    await interactive.getByRole('button', { name: '截图加题', exact: true }).click();
    const capture = await pageFor('capture');
    await capture.locator('.capture-frame-img').waitFor();

    const surface = capture.locator('.capture-desktop');
    const box = await surface.boundingBox();
    if (!box) throw new Error('Missing desktop-selection bounds');
    await capture.mouse.move(box.x + 120, box.y + 120);
    await capture.mouse.down();
    await capture.mouse.move(box.x + 480, box.y + 340, { steps: 6 });
    await capture.mouse.up();

    const editor = capture.locator('.quick-capture-editor');
    await editor.waitFor();
    const kindLabels = await editor.locator('.item-editor-kind button').allInnerTexts();
    if (kindLabels.join(',') !== '单选,多选,判断,作答') {
      throw new Error(`Expected 4 quick kinds (单选,多选,判断,作答), got: ${kindLabels.join(',')}`);
    }
    const saveSelect = editor.getByRole('combobox', { name: '保存位置' });
    await saveSelect.waitFor();
    const firstOption = await saveSelect.locator('option').first().innerText();
    if (!firstOption.includes(dailyName)) {
      throw new Error(`Expected default daily folder "${dailyName}", got "${firstOption}"`);
    }
    await shot(capture, '02-quick-capture-editor');

    await editor.getByRole('radio', { name: 'B', exact: true }).click();
    await editor.getByRole('button', { name: '完成', exact: true }).click();

    await interactive.getByText(dailyName).first().waitFor();
    await shot(interactive, '03-interactive-after-capture');

    await interactive.getByRole('button', { name: '无题练习', exact: true }).click();
    const paperDialog = interactive.getByRole('dialog');
    await paperDialog.waitFor();
    const paperSave = paperDialog.getByRole('combobox', { name: '保存位置' });
    const selectedLabel = await paperSave.locator('option:checked').innerText();
    if (!selectedLabel.includes(dailyName)) {
      throw new Error(`Expected paper dialog to reuse "${dailyName}", got "${selectedLabel}"`);
    }
    await paperDialog.getByRole('radio', { name: 'A', exact: true }).click();
    await paperDialog.getByRole('button', { name: /添加 1 题并进入/ }).click();
    await interactive.getByText('2 道题').first().waitFor();

    await toolbar.getByRole('button', { name: '随堂测练', exact: true }).click();
    const quiz = await pageFor('quiz');
    await quiz.getByRole('heading', { level: 1, name: '随堂测练' }).waitFor();
    if (await quiz.getByText(dailyName).count()) {
      throw new Error('Interactive daily folder leaked into quiz module!');
    }
    await shot(quiz, '04-quiz-isolated');

    if (errors.length) throw new Error(`Renderer errors:\n${errors.join('\n')}`);
    console.log('quick-capture.e2e.ts passed');
  } finally {
    await app.close().catch(() => {});
    rmSync(root, { recursive: true, force: true });
  }
}

void main().catch((error) => {
  console.error(error);
  process.exit(1);
});
