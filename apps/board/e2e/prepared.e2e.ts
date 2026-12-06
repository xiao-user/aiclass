import { type Page } from 'playwright-core';
import { launchBoard } from './launch-board';
import { mkdtempSync, mkdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { createServer } from 'node:http';
import { spawn } from 'node:child_process';
import type { AddressInfo } from 'node:net';
import { IPC } from '../src/shared/ipc-contract';

async function main() {
  const root = mkdtempSync(join(tmpdir(), 'board-prepared-'));
  const shots = resolve(process.argv[2] ?? '/tmp/board-prepared-e2e');
  mkdirSync(shots, { recursive: true });
  const errors: string[] = [];
  let step = 'launch';
  async function launch() {
    const instance = await launchBoard({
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
    await instance.context().addInitScript(() => {
      window.addEventListener('error', (event) => console.error(event.message));
    });
    const observe = (page: Page) => {
      page.on('pageerror', (error) => errors.push(String(error)));
      page.on('console', (message) => {
        if (message.type() === 'error' || message.type() === 'warning')
          errors.push(`${step}: ${page.url()}: ${message.text()}`);
      });
    };
    for (const page of instance.windows()) observe(page);
    instance.on('window', observe);
    await instance.firstWindow();
    await instance.evaluate(({ desktopCapturer, nativeImage, screen }, forceWindows) => {
      if (forceWindows && process.platform !== 'win32') {
        Object.defineProperty(process, 'platform', { value: 'win32' });
        process.getSystemVersion = () => '10.0.26100';
      }
      desktopCapturer.getSources = () => {
        if (process.platform !== 'win32') throw new Error('Unexpected Mac desktop capture');
        const thumbnail = nativeImage.createFromBitmap(Buffer.alloc(1600 * 900 * 4, 255), { width: 1600, height: 900 });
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
      Reflect.set(
        process.getBuiltinModule('child_process'),
        'execFile',
        (
          _file: string,
          args: string[],
          _options: unknown,
          callback: (error: null, out: Buffer | string, err: Buffer | string) => void,
        ) => {
          if (process.platform === 'win32') throw new Error('Windows used the Mac capture helper');
          if (args[0] === '--request-access') return callback(null, 'granted\n', '');
          if (Number(args[1]) !== process.pid) throw new Error('Missing excluded PID');
          const width = Math.ceil(Number(args[4]) * 16),
            height = Math.ceil(Number(args[5]) * 9);
          const data = Buffer.alloc(width * height * 4, 255);
          const png = nativeImage.createFromBitmap(data, { width, height }).toPNG();
          setTimeout(() => callback(null, png, Buffer.alloc(0)), 40);
        },
      );
    }, process.env['AICLASS_E2E_CAPTURE_PLATFORM'] === 'win32');
    return instance;
  }
  const batches: number[] = [];
  const problems = Array.from({ length: 10 }, (_, i) => ({
    id: `bank-${i}`,
    type: 'choice',
    stem: String.raw`题库题 ${i + 1}：如图，在 $\triangle ABC$ 中，$\angle B=90^\circ$，$AB=6\,\mathrm{cm}$，$BC=8\,\mathrm{cm}$。动点 P 从 A 开始沿边 AB 向点 B 运动，动点 Q 同时从点 B 开始沿 BC 向点 C 运动，求运动过程中三角形面积的最大值。$$S=\frac{1}{2}\times AP\times BQ$$请结合图形和运动条件判断下列结论。`,
    options: [
      { key: 'a', text: String.raw`$\frac{9\sqrt{3}}{8}\,\mathrm{cm}^2$` },
      { key: 'b', text: '2' },
      { key: 'c', text: String.raw`$$\sum_{n=1}^{10}\frac{n^2+1}{n+2}$$` },
      { key: 'd', text: '需要结合点的运动范围分段讨论，并检查每段的端点与函数极值，最后比较所有可行结果。'.repeat(3) },
    ],
    figures: [],
    knowledgePointIds: ['m8a-linear-function'],
    bankHit: true,
  }));
  const gateway = createServer((request, response) => {
    const path = new URL(request.url ?? '/', 'http://fixture').pathname;
    const chunks: Buffer[] = [];
    request.on('data', (chunk: Buffer) => chunks.push(chunk));
    request.on('end', () => {
      if (request.method === 'PUT' && path.startsWith('/v1/classroom/archive-figures/')) {
        response.end();
        return;
      }
      const body = chunks.length
        ? (JSON.parse(Buffer.concat(chunks).toString()) as { ids?: string[]; problemIds?: string[] })
        : {};
      const ids = body.ids ?? body.problemIds ?? [];
      response.setHeader('content-type', 'application/json');
      if (path === '/v1/practice/problems' && request.method === 'GET')
        response.end(JSON.stringify({ total: 10, problems }));
      else if (path === '/v1/practice/problems') {
        batches.push(ids.length);
        response.end(JSON.stringify({ problems: problems.filter((item) => ids.includes(item.id)) }));
      } else if (path === '/v1/classroom/keys')
        response.end(
          JSON.stringify({
            keys: ids.map((problemId) => ({
              problemId,
              kind: 'choice',
              option: 'b',
              answerLabel: 'B. $2$',
              solution: '原始解析',
              answerStatus: 'corroborated',
            })),
            missing: [],
          }),
        );
      else if (path === '/v1/classroom/discovery/classes') response.end(JSON.stringify({ classes: [] }));
      else if (path === '/v1/classroom/discovery/rooms') response.end(JSON.stringify({ ok: true }));
      else {
        response.statusCode = 404;
        response.end();
      }
    });
  });
  await new Promise<void>((done) => gateway.listen(0, '127.0.0.1', done));
  const gatewayUrl = `http://127.0.0.1:${(gateway.address() as AddressInfo).port}`;
  let app = await launch();
  let sim: ReturnType<typeof spawn> | undefined;
  let simOutput = '';
  async function pageFor(kind: string): Promise<Page> {
    for (let attempt = 0; attempt < 150; attempt++) {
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
      await new Promise((done) => setTimeout(done, 100));
    }
    throw new Error(`No ${kind} window`);
  }
  const waitState = async (page: Page, predicate: (view: import('../src/shared/board-view').BoardView) => boolean) => {
    for (let i = 0; i < 200; i++) {
      const state = await page.evaluate(() => window.board.getView());
      if (predicate(state)) return state;
      await page.waitForTimeout(50);
    }
    throw new Error('State not reached');
  };
  const waitAnchor = async (page: Page, position: number) => {
    await page.waitForFunction((index) => {
      const document = window.document.querySelector('.prepared-detail')!;
      const article = document.children[index - 1]!;
      const margin = parseFloat(getComputedStyle(article).scrollMarginBlockStart);
      const delta = article.getBoundingClientRect().top - document.getBoundingClientRect().top - margin;
      const expected = Math.max(0, Math.min(document.scrollHeight - document.clientHeight, document.scrollTop + delta));
      return Math.abs(expected - document.scrollTop) < 1;
    }, position);
  };
  const assertAddDock = async (page: Page) => {
    await page.getByRole('navigation', { name: '添加题目' }).waitFor();
    const folders = page.getByRole('complementary', { name: '题组列表' });
    if (await folders.getByRole('button', { name: /^开始练习/ }).count())
      throw new Error('Folder rows still duplicate the send action');
    const management = folders.getByRole('group', { name: '文件夹操作' });
    const placement = await management.evaluate((group) => {
      const aside = group.closest('aside')!.getBoundingClientRect();
      const list = group.previousElementSibling!.getBoundingClientRect();
      const buttons = [...group.querySelectorAll('button')];
      return (
        buttons.length === 3 &&
        (group.getBoundingClientRect().top >= list.bottom - 1 ||
          group.getBoundingClientRect().left >= list.right - 1) &&
        buttons.every((button) => {
          const box = button.getBoundingClientRect();
          return box.x >= aside.x - 1 && box.right <= aside.right + 1 && box.bottom <= aside.bottom + 1;
        })
      );
    });
    if (!placement) throw new Error('Folder management is not grouped below the folder list');
    const geometry = await page.locator('.prepared-footer').evaluate((footer) => {
      const group = footer.querySelector('nav')!.getBoundingClientRect();
      const buttons = [...footer.querySelectorAll('nav button')].map((button) => button.getBoundingClientRect());
      const targets = [...footer.querySelectorAll('button, .window-drag')].map((target) =>
        target.getBoundingClientRect(),
      );
      const mm = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--mm'));
      const windowActions = footer.querySelector('.window-controls')!.getBoundingClientRect();
      const hide = footer.querySelector('[aria-label="收起"]')!.getBoundingClientRect();
      return {
        center: group.x + group.width / 2,
        viewport: innerWidth,
        top: group.y,
        height: innerHeight,
        widths: buttons.map((button) => button.width),
        hideOnRight: hide.x + hide.width / 2 > innerWidth * 0.75 && Math.abs(hide.right - windowActions.right) <= 1,
        touch: buttons.every((button) => button.height >= 24 * mm),
        clipped: targets.some(
          (target) => target.x < 0 || target.y < 0 || target.right > innerWidth + 1 || target.bottom > innerHeight + 1,
        ),
        overlap: targets.some((target, i) =>
          targets
            .slice(i + 1)
            .some(
              (other) =>
                target.x < other.right - 1 &&
                target.right > other.x + 1 &&
                target.y < other.bottom - 1 &&
                target.bottom > other.y + 1,
            ),
        ),
      };
    });
    if (
      Math.abs(geometry.center - geometry.viewport / 2) > 1 ||
      geometry.widths.length !== 2 ||
      Math.max(...geometry.widths) - Math.min(...geometry.widths) > 1 ||
      !geometry.touch ||
      !geometry.hideOnRight ||
      geometry.clipped ||
      geometry.overlap ||
      geometry.top < geometry.height / 2
    )
      throw new Error(`Add-question dock misplaced: ${JSON.stringify(geometry)}`);
  };
  try {
    let classroom = await pageFor('classroom');
    let state = await waitState(classroom, (view) => !!view.lesson && !view.lesson.ended);
    if (!state.lesson?.joinLink) throw new Error('Startup did not enter default classroom');
    const initialLesson = state.lesson.lessonId;
    await classroom.evaluate(() => window.board.command({ c: 'lesson.end' }));
    const toolbar = await pageFor('toolbar');
    await toolbar.getByRole('button', { name: '练习', exact: true }).click();
    let prepared = await pageFor('practice');
    if (!(await prepared.title()).includes('练习')) throw new Error('Wrong page identity');
    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#practice'))!;
      window.setBounds({ ...window.getBounds(), width: 1600, height: 900 });
    });
    await prepared.waitForFunction(() => innerWidth === 1600);
    const initialStart = prepared.getByRole('button', { name: '上课并开始练习', exact: true });
    if (!(await initialStart.isDisabled())) throw new Error('An empty group can start an exercise');
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await assertAddDock(prepared);
    await prepared.screenshot({ path: join(shots, '00-empty-add-dock.png') });

    await prepared.getByRole('button', { name: '新建文件夹', exact: true }).click();
    const naming = prepared.getByRole('dialog', { name: '新建文件夹', exact: true });
    const nameInput = naming.getByRole('textbox', { name: '文件夹名称' });
    await nameInput.waitFor();
    if (
      !(await prepared.locator('.prepared-footer').evaluate((footer) => {
        return (
          footer.querySelectorAll('.window-drag').length === 2 &&
          getComputedStyle(footer).getPropertyValue('-webkit-app-region') === 'no-drag'
        );
      }))
    )
      throw new Error('Both footer drag hints must be present and drag must pause while the folder popover is open');
    if (!(await nameInput.evaluate((input) => document.activeElement === input)))
      throw new Error('Name field did not receive focus');
    await nameInput.fill('   ');
    if (!(await naming.getByRole('button', { name: '创建', exact: true }).isDisabled()))
      throw new Error('Blank folder name is accepted');
    const foldersBefore = (await prepared.evaluate(() => window.board.getView())).preparation!.folders.length;
    await naming.getByRole('button', { name: '取消', exact: true }).click();
    await naming.waitFor({ state: 'hidden' });
    if ((await prepared.evaluate(() => window.board.getView())).preparation!.folders.length !== foldersBefore)
      throw new Error('Cancelled naming created a folder');
    await prepared.getByRole('button', { name: '新建文件夹', exact: true }).click();
    await nameInput.fill('今天');
    await prepared.waitForFunction(() => !document.querySelector('[data-entering]'));
    await naming.evaluate(async (element) => {
      await Promise.all(
        element
          .getAnimations({ subtree: true })
          .filter((animation) => Number.isFinite(animation.effect?.getComputedTiming().endTime))
          .map((animation) => animation.finished.catch(() => {})),
      );
    });
    const corners = await naming.evaluate((dialog) => {
      const outer = dialog.closest('.prepared-name-popover')!;
      const confirm = dialog.querySelector('button[type="submit"]')!;
      const input = dialog.querySelector('input')!;
      const box = outer.getBoundingClientRect(),
        button = confirm.getBoundingClientRect(),
        field = input.getBoundingClientRect();
      return {
        outer: parseFloat(getComputedStyle(outer).borderBottomRightRadius),
        inner: parseFloat(getComputedStyle(confirm).borderBottomRightRadius),
        gap: box.bottom - button.bottom,
        height: button.height,
        referenceHeight: parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--spacing')) * 8,
        libraryDefault: [...dialog.querySelectorAll('.dialog-actions button')].every(
          (button) => button.getAttribute('data-size') === 'default',
        ),
        reference: parseFloat(
          getComputedStyle(document.querySelector('.prepared-add-tools button')!).borderBottomRightRadius,
        ),
        fieldGap: field.x - box.x,
      };
    });
    if (
      Math.abs(corners.outer - corners.inner - corners.gap) > 1 ||
      Math.abs(corners.gap - corners.fieldGap) > 1 ||
      Math.abs(corners.inner - corners.reference) > 1 ||
      Math.abs(corners.height - corners.referenceHeight) > 1 ||
      !corners.libraryDefault
    )
      throw new Error(`Naming corners are inconsistent: ${JSON.stringify(corners)}`);
    await prepared.waitForFunction(() => !document.querySelector('[data-entering]'));
    await prepared.screenshot({ path: join(shots, '00b-name-form.png') });
    await nameInput.press('Enter');
    await waitState(prepared, (view) => view.preparation?.folders.some((folder) => folder.name === '今天') === true);
    await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
    await prepared.getByRole('button', { name: '截图', exact: true }).click();
    const capture = await pageFor('capture');
    await capture.getByRole('region', { name: '截图加题' }).waitFor();
    const select = async (answer: string, portrait = false) => {
      const area = (await capture.locator('.capture-desktop').boundingBox())!;
      await capture.mouse.move(area.width * 0.15, area.height * 0.15);
      await capture.mouse.down();
      await capture.mouse.move(area.width * (portrait ? 0.35 : 0.55), area.height * (portrait ? 0.75 : 0.45), {
        steps: 10,
      });
      await capture.mouse.up();
      const editorPage = await pageFor('capture-editor');
      const editor = editorPage.getByRole('dialog', { name: '设置题目', exact: true });
      const image = editor.locator('img');
      await image.waitFor();
      const ratio = await image.evaluate(async (element) => {
        const img = element as HTMLImageElement;
        await img.decode();
        return Math.abs(img.width / img.height - img.naturalWidth / img.naturalHeight);
      });
      if (ratio > 0.01) throw new Error('Editor image lost aspect ratio');
      await editor.getByRole('radio', { name: answer, exact: true }).click();
      await editor.getByRole('button', { name: '添加并继续', exact: true }).click();
      await editor.waitFor({ state: 'hidden' });
    };
    step = 'capture-landscape';
    await select('A');
    step = 'capture-portrait';
    await select('B', true);
    await capture.getByRole('button', { name: '查看题组（2）', exact: true }).click();
    await capture.getByRole('region', { name: '截图加题' }).waitFor({ state: 'hidden' });
    state = await waitState(prepared, (view) => view.prepared?.drafts.length === 2);
    if (!state.lesson?.ended) throw new Error('Preparation unexpectedly restarted class');
    const today = state.preparation!.activeId;
    await prepared
      .getByRole('button', { name: '预览第 1 题', exact: true })
      .getByText('单选题-截图题', { exact: true })
      .waitFor();
    const cardInsets = await prepared.getByRole('article', { name: '第 1 题', exact: true }).evaluate((card) => {
      const box = card.getBoundingClientRect();
      const heading = card.querySelector('.prepared-question-heading')!.getBoundingClientRect();
      const footer = card.querySelector('.prepared-question-footer')!.getBoundingClientRect();
      const cardRadius = parseFloat(getComputedStyle(card).borderTopLeftRadius);
      const footerStyle = getComputedStyle(card.querySelector('.prepared-question-footer')!);
      const footerRadius = parseFloat(footerStyle.borderTopLeftRadius);
      return {
        expected: parseFloat(footerStyle.paddingTop),
        actual: [heading.top - box.top, box.right - heading.right, box.bottom - footer.bottom, heading.left - box.left],
        radii: [cardRadius, footerRadius],
      };
    });
    if (
      !cardInsets.actual.every((inset) => Math.abs(inset - cardInsets.expected) < 1) ||
      Math.abs(cardInsets.radii[0]! - cardInsets.radii[1]! - cardInsets.expected) > 1
    )
      throw new Error(`Prepared question padding differs across edges: ${JSON.stringify(cardInsets)}`);
    const libraryLayout = await prepared.locator('.prepared-browser').evaluate((browser) => {
      const style = getComputedStyle(browser);
      const folders = browser.querySelector('.prepared-folders')!;
      const outline = browser.querySelector('.prepared-outline')!;
      const library = browser.querySelector('.prepared-library')!;
      const foldersStyle = getComputedStyle(folders);
      const outlineStyle = getComputedStyle(outline);
      return {
        actual: parseFloat(style.columnGap),
        expected: parseFloat(getComputedStyle(document.querySelector('.prepared-app')!).paddingLeft),
        foldersPadding: [foldersStyle.paddingLeft, foldersStyle.paddingTop],
        outlinePadding: [outlineStyle.paddingLeft, outlineStyle.paddingTop],
        grouped: folders.parentElement === library && outline.parentElement === library,
      };
    });
    if (
      Math.abs(libraryLayout.actual - libraryLayout.expected) > 1 ||
      !libraryLayout.grouped ||
      !libraryLayout.foldersPadding.every((padding) => Math.abs(parseFloat(padding) - libraryLayout.expected) < 1) ||
      !libraryLayout.outlinePadding.every((padding) => Math.abs(parseFloat(padding) - libraryLayout.expected) < 1)
    )
      throw new Error(`Prepared Finder columns use inconsistent spacing: ${JSON.stringify(libraryLayout)}`);
    const cardWidth = await prepared.getByRole('article', { name: '第 1 题', exact: true }).evaluate((card) => {
      const cardBox = card.getBoundingClientRect();
      const detail = card.parentElement!;
      const detailBox = detail.getBoundingClientRect();
      return {
        left: cardBox.left - detailBox.left - detail.clientLeft,
        right: detailBox.left + detail.clientLeft + detail.clientWidth - cardBox.right,
      };
    });
    if (Math.abs(cardWidth.left) > 1 || Math.abs(cardWidth.right) > 1)
      throw new Error(`Prepared question does not fill the reading column: ${JSON.stringify(cardWidth)}`);
    await prepared.locator('.prepared-question img').first().waitFor();
    const pictureCorners = await prepared
      .locator('.prepared-question img')
      .first()
      .evaluate((image) => {
        const reference = document.querySelector('.prepared-start-tools button')!;
        return {
          inner: parseFloat(getComputedStyle(image).borderTopLeftRadius),
          reference: parseFloat(getComputedStyle(reference).borderTopLeftRadius),
        };
      });
    if (Math.abs(pictureCorners.reference - pictureCorners.inner) > 1)
      throw new Error(`Question image corners are inconsistent: ${JSON.stringify(pictureCorners)}`);

    await prepared.screenshot({ path: join(shots, '01-mixed-preparation.png') });
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await prepared.getByRole('button', { name: '新建文件夹', exact: true }).click();
    await prepared.getByRole('textbox', { name: '文件夹名称' }).fill('明天');
    await prepared.getByRole('button', { name: '创建', exact: true }).click();
    await waitState(prepared, (view) => view.preparation?.activeId !== today && view.prepared?.drafts.length === 0);
    step = 'paper-add';
    await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
    await prepared.getByRole('button', { name: '使用线下教案', exact: true }).click();
    const paper = prepared.getByRole('dialog', { name: '使用线下教案', exact: true });
    await paper.getByRole('textbox', { name: '教案名称或页码（选填）', exact: true }).fill('明天 · 第 3 页');
    await paper.getByRole('textbox', { name: '题号', exact: true }).fill('12');
    await paper.getByRole('textbox', { name: '按题号顺序填写答案', exact: true }).fill('A');
    await prepared.screenshot({ path: join(shots, '01d-paper-questions.png') });
    await paper.getByRole('button', { name: '添加 1 题', exact: true }).click();
    state = await waitState(prepared, (view) => view.prepared?.drafts.length === 1);
    const paperItem = state.prepared!.drafts[0]!;
    if (paperItem.printedNumber !== 12 || paperItem.figureUrls.length !== 0)
      throw new Error('Printed number or paper question source was lost');
    await prepared.getByRole('button', { name: '编辑第 12 题', exact: true }).click();
    await prepared
      .getByRole('dialog', { name: '编辑备课题目' })
      .getByRole('textbox')
      .fill('请对照纸质教案：明天 · 第 4 页');
    await prepared.getByRole('button', { name: '保存题目', exact: true }).click();
    await prepared.getByRole('button', { name: '重命名', exact: true }).click();
    const rename = prepared.getByRole('dialog', { name: '重命名文件夹', exact: true });
    if ((await rename.getByRole('textbox').inputValue()) !== '明天') throw new Error('Rename lost original name');
    await rename.getByRole('textbox').fill('取消的名称');
    await rename.getByRole('textbox').press('Escape');
    await rename.waitFor({ state: 'hidden' });
    await prepared.getByRole('button', { name: '明天（1）', exact: true }).waitFor();
    await prepared.getByRole('button', { name: '重命名', exact: true }).click();
    await rename.getByRole('textbox').fill('明天 · 八年级数学一次函数与几何综合复习');
    await rename.getByRole('textbox').press('Enter');
    await prepared.getByRole('button', { name: '明天 · 八年级数学一次函数与几何综合复习（1）', exact: true }).waitFor();
    await prepared.getByRole('button', { name: '重命名', exact: true }).click();
    await rename.getByRole('textbox').fill('明天');
    await rename.getByRole('button', { name: '保存', exact: true }).click();
    await prepared.getByRole('button', { name: '今天（2）', exact: true }).click();
    await waitState(prepared, (view) => view.preparation?.activeId === today);
    await prepared.evaluate(
      (url) => window.board.command({ c: 'gateway.set', url, token: 'tok-preparation-0123456789' }),
      gatewayUrl,
    );
    step = 'bank-add';
    await prepared.getByRole('button', { name: '从题库添加', exact: true }).click();
    const bank = prepared.getByRole('dialog').filter({ hasText: '从题库选' });
    await bank.getByRole('radio', { name: '一次函数', exact: true }).click();
    await bank.getByRole('checkbox').first().waitFor();
    await bank.locator('.bank-row').last().locator('.math-display').first().waitFor();
    const rowGeometry = await bank.locator('.bank-row').evaluateAll((rows) =>
      rows.map((row) => {
        const box = row.getBoundingClientRect(),
          content = row.querySelector('.bank-row-content')!.getBoundingClientRect();
        return {
          top: box.y,
          bottom: box.bottom,
          height: box.height,
          contentBottom: content.bottom,
          shrink: getComputedStyle(row).flexShrink,
        };
      }),
    );
    if (
      rowGeometry.some(
        (row, i) => row.contentBottom > row.bottom + 1 || (i > 0 && row.top < rowGeometry[i - 1]!.bottom - 1),
      )
    )
      throw new Error(`Long bank questions overlap: ${JSON.stringify(rowGeometry)}`);
    await prepared.waitForFunction(() => !document.querySelector('[data-entering]'));
    await prepared.screenshot({ path: join(shots, '01b-long-bank-questions.png') });
    const bankActionsBefore = (await bank.locator('.bank-actions').boundingBox())!;
    const closeBank = (await bank.getByRole('button', { name: '关闭', exact: true }).boundingBox())!;
    const addBank = (await bank.getByRole('button', { name: /放进来/ }).boundingBox())!;
    if (
      Math.abs(closeBank.y - addBank.y) > 1 ||
      closeBank.y < (await bank.boundingBox())!.y + (await bank.boundingBox())!.height / 2
    )
      throw new Error('Bank confirmation actions are not in one bottom row');

    for (const row of await bank.locator('.bank-row').all()) await row.click();
    const bankActionsAfter = (await bank.locator('.bank-actions').boundingBox())!;
    if (Math.abs(bankActionsBefore.y - bankActionsAfter.y) > 1)
      throw new Error('Question scrolling moved primary actions');
    await bank.getByRole('button', { name: /放进来.*10/ }).click();
    state = await waitState(prepared, (view) => view.prepared?.drafts.length === 12);
    if (JSON.stringify(batches) !== JSON.stringify([8, 2]))
      throw new Error(`Bank chunks incorrect: ${JSON.stringify(batches)}`);
    if (state.prepared!.drafts[2]?.options[1]?.text !== '2' || state.prepared!.drafts[2]?.solution !== '原始解析')
      throw new Error('Bank metadata lost');
    await prepared.getByRole('button', { name: '预览第 3 题', exact: true }).click();
    const formulaQuestion = prepared.getByRole('article', { name: '第 3 题', exact: true });
    await formulaQuestion.locator('.muted .math-formula').waitFor();
    await formulaQuestion.scrollIntoViewIfNeeded();
    for (const mode of ['dark', 'light'] as const) {
      await prepared.evaluate((mode) => {
        localStorage.setItem('aiclass.theme.v1', mode);
        window.dispatchEvent(new StorageEvent('storage', { key: 'aiclass.theme.v1', newValue: mode }));
      }, mode);
      await prepared.waitForFunction(
        (mode) =>
          document.documentElement.classList.contains(mode) &&
          document.getAnimations().every((animation) => animation.playState !== 'running'),
        mode,
      );
      const formulas = await formulaQuestion.locator('.math-formula').evaluateAll((nodes) =>
        nodes.map((node) => {
          const style = getComputedStyle(node);
          const box = node.getBoundingClientRect();
          return {
            color: style.color,
            inherited: getComputedStyle(node.parentElement!).color,
            ink: style.backgroundColor,
            mask: style.maskImage,
            filter: style.filter,
            visible: box.width > 0 && box.height > 0,
          };
        }),
      );
      if (
        !formulas.length ||
        formulas.some(
          (formula) =>
            formula.color !== formula.inherited ||
            formula.ink !== formula.color ||
            !formula.mask.includes('data:image/svg+xml') ||
            formula.filter !== 'none' ||
            !formula.visible,
        )
      )
        throw new Error(`Prepared ${mode} formulas lose inherited ink: ${JSON.stringify(formulas)}`);
      await prepared.screenshot({ path: join(shots, `01c-formulas-${mode}.png`) });
    }
    await prepared.getByRole('button', { name: '明天（1）', exact: true }).click();
    await waitState(prepared, (view) => view.prepared?.drafts.length === 1);
    if (await prepared.getByRole('button', { name: /开始练习/ }).count())
      throw new Error('Editor exposes a second way to start');
    await prepared.getByRole('button', { name: '完成编辑', exact: true }).click();
    if ((await prepared.getByRole('article').count()) !== 1) throw new Error('Selected group did not update preview');
    await prepared.getByRole('button', { name: '今天（12）', exact: true }).click();
    await waitState(prepared, (view) => view.preparation?.activeId === today);
    step = 'send-settings';
    await prepared.getByRole('button', { name: '预览第 3 题', exact: true }).click();
    await waitAnchor(prepared, 3);
    await prepared.screenshot({ path: join(shots, '02-practice-library.png') });
    await prepared.getByRole('button', { name: '练习设置', exact: true }).click();
    let send = prepared.getByRole('dialog', { name: '练习设置', exact: true });
    await send.waitFor();
    await prepared.waitForFunction(() => !document.querySelector('[data-entering]'));
    const sendOverflow = await send.evaluate((dialog) => {
      const box = dialog.getBoundingClientRect();
      return [...dialog.querySelectorAll('button, [role="radio"]')].some((control) => {
        const rect = control.getBoundingClientRect();
        return rect.x < box.x || rect.right > box.right;
      });
    });
    if (sendOverflow) throw new Error('Send options overflow compact confirmation');
    await prepared.screenshot({ path: join(shots, '02-send-confirmation.png') });

    await send.getByRole('radio', { name: '1 分钟', exact: true }).click();
    await send.getByText('允许改答', { exact: true }).click();
    await send.getByRole('button', { name: '取消', exact: true }).click();
    step = 'restart';
    await app.close();
    app = await launch();
    classroom = await pageFor('classroom');
    state = await waitState(classroom, (view) => !!view.lesson && !view.lesson.ended);
    if (state.lesson!.lessonId === initialLesson) throw new Error('Ended class was incorrectly resumed');
    const savedFolder = state.preparation?.activeId;
    const taskToolbar = await pageFor('toolbar');
    if (await taskToolbar.getByRole('button', { name: /^(出题|备课)$/ }).count())
      throw new Error('Duplicate preparation entry remains');
    await taskToolbar.getByRole('button', { name: '练习', exact: true }).click();
    prepared = await pageFor('practice');
    await waitState(prepared, (view) => view.window?.activeTool === 'practice');
    const recalled = await prepared.evaluate(() => window.board.getView());
    if (
      recalled.preparation?.activeId !== savedFolder ||
      recalled.prepared?.drafts.length !== 12 ||
      !recalled.window?.windows.find((window) => window.kind === 'practice')?.visible ||
      app.windows().some((page) => page.url().endsWith('#prepared'))
    )
      throw new Error('Toolbar task did not recall the saved preparation page');
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    await assertAddDock(prepared);
    state = await waitState(prepared, (view) => view.prepared?.drafts.length === 12);
    if (state.prepared!.drafts[1]?.key.answerLabel !== 'B') throw new Error('Restart lost answer');
    if (
      (await prepared.getByRole('navigation', { name: '题目目录', exact: true }).getByRole('button').count()) !== 12 ||
      (await prepared.locator('.prepared-question').count()) !== 12
    )
      throw new Error('Preparation does not show the complete document and its twelve anchors');
    if (
      (await prepared.locator('.prepared-detail-heading').count()) ||
      (await prepared.getByRole('button', { name: /[上下]一道备课题/ }).count())
    )
      throw new Error('Duplicate folder heading or horizontal question navigation remains');
    for (const position of [1, 2]) {
      await prepared.getByRole('button', { name: `预览第 ${position} 题`, exact: true }).click();
      await waitAnchor(prepared, position);
      const image = prepared.getByRole('article', { name: `第 ${position} 题`, exact: true }).locator('img');
      await image.waitFor();
      const valid = await image.evaluate(async (element) => {
        const img = element as HTMLImageElement;
        await img.decode();
        const rect = img.getBoundingClientRect();
        return {
          width: rect.width,
          height: rect.height,
          naturalWidth: img.naturalWidth,
          naturalHeight: img.naturalHeight,
          maxHeight: Math.min(
            innerHeight * 0.4,
            parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--mm')) * 260,
          ),
        };
      });
      if (Math.abs(valid.width / valid.height - valid.naturalWidth / valid.naturalHeight) > 0.01)
        throw new Error(`Prepared review image lost aspect ratio: ${JSON.stringify(valid)}`);
      if (
        valid.width > valid.naturalWidth + 1 ||
        valid.height > valid.naturalHeight + 1 ||
        valid.height > valid.maxHeight + 1
      )
        throw new Error(`Prepared review image enlarged or exceeds its height limit: ${JSON.stringify(valid)}`);
    }
    await prepared.screenshot({ path: join(shots, '02-restored-folders.png') });
    await prepared.getByRole('button', { name: '预览第 3 题', exact: true }).click();
    await waitAnchor(prepared, 3);
    const originalOrder = state.prepared!.drafts.map((item) => item.problemId);
    const thirdHeight = (await prepared.getByRole('article', { name: '第 3 题', exact: true }).boundingBox())!.height;
    const scrollBefore = await prepared.locator('.prepared-detail').evaluate((element) => element.scrollTop);
    await prepared.locator('.prepared-detail').hover();
    await prepared.mouse.wheel(0, thirdHeight);
    await prepared.waitForFunction(
      (previous) => document.querySelector('.prepared-detail')!.scrollTop > previous + 50,
      scrollBefore,
    );
    await prepared.waitForFunction(() => {
      const document = window.document.querySelector('.prepared-detail')!;
      const next = document.children[3]!.getBoundingClientRect();
      const viewport = document.getBoundingClientRect();
      return next.top < viewport.bottom && next.bottom > viewport.top;
    });
    await prepared.getByRole('button', { name: '预览第 3 题', exact: true }).click();
    await waitAnchor(prepared, 3);
    const afterNavigation = (await prepared.evaluate(() => window.board.getView())).prepared!.drafts.map(
      (item) => item.problemId,
    );
    if (JSON.stringify(originalOrder) !== JSON.stringify(afterNavigation))
      throw new Error('Anchor navigation or document scrolling changed question order');
    if ((await prepared.locator('.prepared-browser').boundingBox())!.y < 0)
      throw new Error('Review scrolling moved window controls off-screen');
    await assertAddDock(prepared);
    await prepared.screenshot({ path: join(shots, '02b-bank-questions.png') });
    await prepared.getByRole('button', { name: '移除第 3 题', exact: true }).click();
    await prepared.getByRole('button', { name: '撤销移除', exact: true }).waitFor();
    await assertAddDock(prepared);
    await prepared.screenshot({ path: join(shots, '02c-undo-add-dock.png') });
    await prepared.getByRole('button', { name: '撤销移除', exact: true }).click();
    await waitState(prepared, (view) => view.prepared?.drafts.length === 12);
    await assertAddDock(prepared);
    const resumedId = state.lesson!.lessonId;
    step = 'restart';
    await app.close();
    app = await launch();
    classroom = await pageFor('classroom');
    state = await waitState(classroom, (view) => !!view.lesson && !view.lesson.ended);
    if (state.lesson!.lessonId !== resumedId) throw new Error('Startup did not resume unfinished classroom');
    await classroom.evaluate(() => window.board.command({ c: 'lesson.end' }));
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    prepared = await pageFor('practice');
    step = 'send-settings';
    await prepared.getByRole('button', { name: '练习设置', exact: true }).click();
    send = prepared.getByRole('dialog', { name: '练习设置', exact: true });
    await send.getByRole('radio', { name: '1 分钟', exact: true }).click();
    await send.getByText('允许改答', { exact: true }).click();
    await send.getByRole('button', { name: '保存设置', exact: true }).click();
    await send.waitFor({ state: 'hidden' });
    await prepared.getByRole('button', { name: '上课并开始练习', exact: true }).click();
    await prepared.getByText('作答中', { exact: true }).waitFor();
    await prepared.screenshot({ path: join(shots, '02-practice-progress.png') });
    state = await waitState(prepared, (view) => view.lesson?.items.length === 12 && !view.lesson.ended);
    if (state.lesson!.items.some((item) => !item.timerEndsAt || item.timerEndsAt < Date.now() + 50000))
      throw new Error('Time limits lost');
    if (state.prepared?.drafts.length !== 12 || state.prepared.allowChange)
      throw new Error('Publication deleted questions or lost settings');
    await prepared.evaluate(() => window.board.command({ c: 'roster.set', className: '备课验证', text: '1 测试学生' }));
    sim = spawn(
      process.env['DART'] ?? 'dart',
      ['run', 'bin/classroom_sim.dart', '--link', state.lesson?.joinLink ?? '', '--students', '1', '--think-ms', '50'],
      { cwd: resolve(import.meta.dirname, '../../../packages/classroom-protocol/dart') },
    );
    sim.stdout?.on('data', (chunk: Buffer) => (simOutput += chunk.toString()));
    sim.stderr?.on('data', (chunk: Buffer) => (simOutput += chunk.toString()));
    state = await waitState(prepared, (view) => (view.lesson?.pending.length ?? 0) > 0);
    await prepared.evaluate(
      (pendingId) => window.board.command({ c: 'join.confirm', pendingId, accept: true }),
      state.lesson!.pending[0]!.pendingId,
    );
    await waitState(prepared, (view) => view.lesson?.items.every((item) => item.submitted === 1) === true);
    await prepared.getByRole('button', { name: '收卷', exact: true }).click();
    const statistics = prepared.getByRole('region', { name: '练习统计', exact: true });
    await statistics.getByRole('heading', { name: '今天', exact: true }).waitFor();
    await prepared.screenshot({ path: join(shots, '02-practice-statistics.png') });
    await prepared.evaluate(() => window.board.command({ c: 'lesson.end' }));
    await statistics.getByRole('button', { name: '返回题组', exact: true }).click();
    await prepared.getByRole('button', { name: '编辑题目', exact: true }).click();
    for (let i = 0; i < 200 && !simOutput.includes('SIM='); i++) await prepared.waitForTimeout(50);
    const summary = JSON.parse(
      simOutput
        .split('\n')
        .find((line) => line.startsWith('SIM='))
        ?.slice(4) ?? '{}',
    ) as { acks?: number; errors?: number };
    if (summary.acks !== 12 || summary.errors !== 0)
      throw new Error(`Student did not receive/answer entire folder: ${simOutput}`);
    step = 'small-window';
    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#practice'))!;
      window.setBounds({ ...window.getBounds(), width: 900, height: 480 });
    });
    await prepared.getByRole('button', { name: '明天（1）', exact: true }).click();
    await prepared
      .getByRole('region', { name: '题目预览', exact: true })
      .getByText('请对照纸质教案：明天 · 第 4 页', { exact: true })
      .waitFor();
    await assertAddDock(prepared);
    await prepared.screenshot({ path: join(shots, '03-small-preparation.png') });
    if (await prepared.locator('body').evaluate((body) => body.scrollWidth > innerWidth))
      throw new Error('Small preparation window overflows');
    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#practice'))!;
      window.setBounds({ ...window.getBounds(), width: 390, height: 740 });
    });
    await prepared.waitForFunction(() => innerWidth === 390);
    await assertAddDock(prepared);
    await prepared.screenshot({ path: join(shots, '04-compact-add-dock.png') });
    await prepared.getByRole('button', { name: '截图添加', exact: true }).click();
    await prepared.getByRole('button', { name: '使用线下教案', exact: true }).click();
    await prepared.getByRole('dialog', { name: '使用线下教案', exact: true }).waitFor();
    const editorOverflow = await prepared
      .getByRole('dialog', { name: '使用线下教案', exact: true })
      .evaluate((dialog) => {
        const box = dialog.getBoundingClientRect();
        return [...dialog.querySelectorAll('button, input, [role="radio"]')].some((control) => {
          const rect = control.getBoundingClientRect();
          return rect.x < box.x || rect.right > box.right;
        });
      });
    if (editorOverflow) throw new Error('Editor controls overflow compact window');

    await prepared
      .getByRole('dialog', { name: '使用线下教案', exact: true })
      .getByRole('button', { name: '取消', exact: true })
      .click();
    await prepared.evaluate(async () => {
      for (let index = 1; index <= 20; index++)
        await window.board.command({ c: 'prepared.create', name: `第${index}次课 · 一次函数与几何综合复习资料` });
    });
    await prepared.getByRole('button', { name: '第20次课 · 一次函数与几何综合复习资料（0）', exact: true }).waitFor();
    const listFit = await prepared.locator('.prepared-folder-list').evaluate((list) => {
      const selected = list.querySelector('[aria-pressed="true"]')!.getBoundingClientRect(),
        box = list.getBoundingClientRect();
      return (
        (list.scrollHeight > list.clientHeight || list.scrollWidth > list.clientWidth) &&
        selected.y >= box.y - 1 &&
        selected.bottom <= box.bottom + 1 &&
        selected.x >= box.x - 1 &&
        selected.right <= box.right + 1
      );
    });
    if (!listFit) throw new Error('Long folder list lost selected row');
    await assertAddDock(prepared);
    await prepared.screenshot({ path: join(shots, '05-long-folder-list.png') });
    if (errors.length) throw new Error(errors.join('\n'));

    step = 'bank-ipc-unavailable';
    await app.evaluate(({ ipcMain }, channel) => ipcMain.removeHandler(channel), IPC.bank);
    await prepared.getByRole('button', { name: '从题库添加', exact: true }).click();
    const picker = prepared.getByRole('dialog', { name: '从题库选' });
    await picker.getByRole('radio', { name: '三角形', exact: true }).click();
    await picker.getByText('题库暂时无法读取，请重试', { exact: true }).waitFor();
    await prepared.screenshot({ path: join(shots, '06-bank-ipc-unavailable.png') });
    await app.evaluate(({ ipcMain }, channel) => {
      ipcMain.handle(channel, () => ({ ok: true, q: 'list', total: 0, problems: [] }));
    }, IPC.bank);
    await picker.getByRole('button', { name: '重试', exact: true }).click();
    await picker.getByText('这个知识点没有这类题', { exact: true }).waitFor();
    const unexpected = errors.filter((error) => !error.includes('[bank list] Error: Error invoking remote method'));
    if (unexpected.length) throw new Error(unexpected.join('\n'));
    console.log(
      'default/resumed classroom, offline folders, screenshot+bank+manual, restart, 12-question send, Dart snapshot/answers, proportional images, small layout and bank IPC failure: passed',
    );
  } catch (error) {
    for (const page of app.windows()) {
      if (page.url().endsWith('#capture') || page.url().endsWith('#practice')) {
        console.error(await page.locator('body').innerText());
        await page.screenshot({
          path: join(shots, page.url().endsWith('#practice') ? 'failure-prepared.png' : 'failure.png'),
        });
      }
    }
    throw error;
  } finally {
    sim?.kill();
    gateway.close();
    step = 'restart';
    await app.close();
    rmSync(root, { recursive: true, force: true });
  }
}
void main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
