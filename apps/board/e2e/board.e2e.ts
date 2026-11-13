// 端到端：启动打包后的大屏端（不显示窗口），Dart 模拟学生端当 6 个学生，按老师的操作顺序点一遍界面，每一步截图。
// 用法（先 npm run build）：npx tsx e2e/board.e2e.ts <截图目录>
// 需要 Electron 二进制（node node_modules/electron/install.js）和 Flutter 自带的 dart（DART 环境变量可指定）。
import { spawn } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { _electron as electron, type Page } from 'playwright-core';
import type { BoardView } from '../src/shared/board-view';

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

async function shot(page: Page, name: string): Promise<void> {
  await sleep(250);
  await page.screenshot({ path: join(shots, `${name}.png`) });
  console.log(`shot ${name}`);
}

/** 假网关：只回题库取题和取答案键（真网关在开发机上连着 iPad，不拿来跑测试），记下收到的令牌。 */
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
    else {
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
  const app = await electron.launch({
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
    // 无界面模式下主窗口和工具条都会建，按地址挑主窗口
    let main: Page | undefined;
    for (let i = 0; i < 100 && main === undefined; i += 1) {
      main = app.windows().find((page) => !page.url().includes('#toolbar') && page.url().startsWith('app://'));
      if (main === undefined) await sleep(100);
    }
    if (main === undefined) throw new Error('main window not found');
    await main.waitForLoadState('domcontentloaded');
    const errors: string[] = [];
    main.on('console', (message) => {
      if (message.type() === 'error') errors.push(message.text());
    });
    main.on('pageerror', (error) => errors.push(String(error)));
    await main.getByRole('button', { name: '导入名册' }).waitFor({ timeout: 20_000 });
    await shot(main, '01-start-empty');

    await main.getByRole('button', { name: '导入名册' }).click();
    await main.getByRole('textbox', { name: '班级（如 初二（3）班）' }).fill('初二（3）班');
    await main
      .locator('textarea')
      .fill(['座号 姓名', ...Array.from({ length: 8 }, (_, i) => `${i + 1} 学生${i + 1}`)].join('\n'));
    await main.getByRole('button', { name: '保存' }).click();
    await waitView(main, (view) => view.roster.students.length === 8);
    // 题库连假网关（课前备好的题，F 第 7 节）
    await main.getByRole('button', { name: '设置' }).click();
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
    await shot(main, '03-join-qr');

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
    // 一个一个确认：每点一次，等界面上的列表真的少一个（主进程的状态 100 ms 推一次）再点下一个
    const confirms = main.getByRole('button', { name: '确认' });
    for (let left = STUDENTS; left > 0; left -= 1) {
      await confirms.first().click();
      for (let i = 0; i < 100 && (await confirms.count()) >= left; i += 1) await sleep(50);
    }
    await waitView(main, (view) => view.lesson?.counts.online === STUDENTS);
    await shot(main, '05-joined');

    await main.getByRole('button', { name: '检查全班' }).first().click();
    await main.locator('input[placeholder="题干（截屏题可以不写）"]').fill('一次函数 y = 2x + 1 的图像经过第几象限？');
    await main.getByRole('radiogroup', { name: '答案' }).getByRole('radio', { name: 'B' }).click();
    await shot(main, '06-composer');
    await main.getByRole('button', { name: '发出' }).click();
    await waitView(main, (view) => (view.lesson?.items[0]?.submitted ?? 0) >= 1);
    await shot(main, '07-collecting');
    await waitView(main, (view) => view.lesson?.items[0]?.submitted === STUDENTS);
    await main.getByRole('button', { name: '收卷' }).click();
    await waitView(main, (view) => view.lesson?.items[0]?.status === 'closed');
    await shot(main, '08-distribution');
    await main.getByRole('button', { name: '揭晓' }).click();
    await waitView(main, (view) => view.lesson?.items[0]?.status === 'revealed');
    await shot(main, '09-revealed');
    await main.getByRole('button', { name: '继续' }).click();

    await main.getByRole('button', { name: '抢答' }).first().click();
    await waitView(main, (view) => view.lesson?.buzz?.phase === 'closed', 20_000);
    await shot(main, '10-buzz-winner');
    await main.getByRole('button', { name: '继续' }).click();

    await main.getByRole('button', { name: '点名' }).first().click();
    await main.getByRole('dialog').getByRole('button', { name: '点名', exact: true }).click();
    await waitView(main, (view) => view.lesson?.lastPick != null);
    await shot(main, '11-pick');
    await main.getByRole('button', { name: '关闭' }).click();

    // 课前备好的题：从题库选一道，答案键从网关来（已印证），发出去、收卷、揭晓
    await main.getByRole('button', { name: '检查全班' }).first().click();
    await main.getByRole('dialog').getByRole('button', { name: '从题库选' }).click();
    const picker = main.getByRole('dialog', { name: '从题库选' });
    await picker.getByRole('radio', { name: '九年级' }).click();
    await picker.getByRole('radio', { name: '圆', exact: true }).click();
    await picker.locator('.bank-row').first().click();
    if (!(await picker.getByRole('checkbox').first().isChecked())) throw new Error('题库里的题没勾上');
    await picker.getByRole('button', { name: /放进来/ }).click();
    await main.locator('.bank-stem').first().waitFor();
    await shot(main, '12-bank-item');
    await main.getByRole('button', { name: '发出' }).click();
    await waitView(main, (view) => view.lesson?.items[1]?.submitted === STUDENTS, 30_000);
    await main.getByRole('button', { name: '收卷' }).click();
    await waitView(main, (view) => view.lesson?.items[1]?.status === 'closed');
    await main.getByRole('button', { name: '揭晓' }).click();
    const bankRevealed = await waitView(main, (view) => view.lesson?.items[1]?.status === 'revealed');
    await shot(main, '13-bank-revealed');
    const bankItem = bankRevealed.lesson!.items[1]!;
    if (bankItem.source !== 'bank' || bankItem.evidence !== 'objective') {
      throw new Error(`bank item: source ${bankItem.source}, evidence ${String(bankItem.evidence)}`);
    }
    if (!gateway.tokens.includes('Bearer tok-board-0123456789')) throw new Error('gateway never got the board token');
    await main.getByRole('button', { name: '继续' }).click();

    await main.getByRole('button', { name: '报告' }).first().click();
    await sleep(500);
    await shot(main, '14-report');
    await main.getByRole('button', { name: '关闭' }).click();

    // 画布：函数图（带坐标系）、公式、插入题目，再投到学生平板（D 的 US-13、US-14）
    await main.getByRole('button', { name: '画布' }).first().click();
    await main.locator('.excalidraw').waitFor({ timeout: 30_000 });
    const bar = main.locator('.canvas-bar');
    await bar.getByRole('button', { name: '函数图' }).click();
    await main.locator('input[placeholder^="例如 2x+1"]').fill('x^2 - 2x - 1');
    await main.getByRole('dialog').getByRole('button', { name: '放到画布' }).click();
    await bar.getByRole('button', { name: '公式' }).click();
    await main.locator('input[placeholder^="写 LaTeX"]').fill('x=\\frac{-b\\pm\\sqrt{b^2-4ac}}{2a}');
    await main.locator('img.formula-preview').waitFor({ timeout: 20_000 });
    await main.getByRole('dialog').getByRole('button', { name: '放到画布' }).click();
    await bar.getByRole('button', { name: '插入题目' }).click();
    await shot(main, '15-canvas');
    await bar.getByRole('button', { name: '投到平板' }).click();
    await waitView(main, (view) => view.lesson?.projecting === true);
    await shot(main, '16-canvas-projecting');
    await bar.getByRole('button', { name: '关闭' }).click();
    await waitView(main, (view) => view.lesson?.projecting === false);

    const toolbar = app.windows().find((page) => page.url().includes('#toolbar'));
    if (toolbar !== undefined) await shot(toolbar, '17-toolbar');

    await main.getByRole('button', { name: '下课' }).click();
    await waitView(main, (view) => view.lesson?.ended === true);
    await shot(main, '18-ended');
    await new Promise<void>((resolveExit) => {
      sim?.once('exit', () => resolveExit());
      setTimeout(resolveExit, 20_000);
    });
    const simLine = simOutputRef.value.split('\n').find((line) => line.startsWith('SIM='));
    console.log(simLine ?? 'SIM line missing');
    console.log(`renderer errors: ${errors.length === 0 ? 'none' : errors.join(' | ')}`);
    // 学生端：都加入了、都收到下课、没有协议错误；投屏的图每个人都取到了
    const summary = JSON.parse(simLine?.slice(4) ?? '{}') as Record<string, number | undefined>;
    const problems = [
      summary['joined'] === STUDENTS ? null : `joined ${summary['joined']}`,
      summary['ended'] === STUDENTS ? null : `ended ${summary['ended']}`,
      summary['errors'] === 0 ? null : `errors ${summary['errors']}`,
      (summary['sceneImages'] ?? 0) >= STUDENTS ? null : `sceneImages ${summary['sceneImages']}`,
      errors.length === 0 ? null : 'renderer errors',
    ].filter((problem) => problem !== null);
    if (problems.length > 0) throw new Error(`e2e failed: ${problems.join(', ')}`);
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
