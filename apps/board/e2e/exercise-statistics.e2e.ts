import { mkdirSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import WebSocket from 'ws';
import { type Page } from 'playwright-core';
import { launchBoard } from './launch-board';
import type { ClientFrame, HubFrame, AnswerSubmitBody } from '@aiclass/classroom-protocol';
import type { BoardView } from '../src/shared/board-view';
import type { ItemDraftInput } from '../src/shared/commands';
import { parseJoinLink } from '../src/main/hub/net/join-link';
import { FileStore } from '../src/main/hub/store/file-store';

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));
async function waitView(page: Page, predicate: (view: BoardView) => boolean) {
  for (let i = 0; i < 200; i++) {
    const view = await page.evaluate(() => window.board.getView());
    if (predicate(view)) return view;
    await sleep(50);
  }
  throw new Error('Classroom state not reached');
}
class Student {
  readonly frames: HubFrame[] = [];
  readonly installId = randomUUID();
  private seq = 0;
  readonly ws: WebSocket;
  constructor(ws: WebSocket) {
    this.ws = ws;
    ws.on('message', (data: Buffer) => this.frames.push(JSON.parse(data.toString()) as HubFrame));
  }
  send(frame: Omit<ClientFrame, 'v' | 'id' | 'seq' | 'sentAt'>) {
    const seq = ++this.seq;
    this.ws.send(
      JSON.stringify({
        ...frame,
        v: 1,
        id: `01JD3Q7Z0000000000000${String(seq).padStart(5, '0')}`,
        seq,
        sentAt: new Date().toISOString(),
      }),
    );
  }
  async next<T extends HubFrame['type']>(type: T) {
    for (let i = 0; i < 200; i++) {
      const found = this.frames.find((frame) => frame.type === type);
      if (found) return found as Extract<HubFrame, { type: T }>;
      await sleep(20);
    }
    throw new Error(`Missing ${type}: ${this.frames.map((frame) => frame.type).join(',')}`);
  }
}
async function main() {
  const root = mkdtempSync(join(tmpdir(), 'aiclass-exercise-stats-'));
  const shots = resolve(process.argv[2] ?? '/tmp/aiclass-exercise-statistics');
  mkdirSync(shots, { recursive: true });
  const errors: string[] = [];
  const students: Student[] = [];
  const launch = () =>
    launchBoard({
      args: ['.', `--user-data-dir=${join(root, 'chrome')}`],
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
  await app.evaluate(({ nativeTheme }) => {
    nativeTheme.themeSource = 'light';
  });
  const observe = (page: Page) => {
    page.on('pageerror', (error) => errors.push(String(error)));
    page.on('console', (message) => {
      if (message.type() === 'error') errors.push(message.text());
    });
  };
  for (const page of app.windows()) observe(page);
  app.on('window', observe);
  const pageFor = async (hash: string) => {
    for (let i = 0; i < 200; i++) {
      const page = app
        .windows()
        .find((page) => (hash ? page.url().endsWith(`#${hash}`) : !!page.url() && !page.url().includes('#')));
      if (page) {
        await page.waitForLoadState();
        return page;
      }
      await sleep(50);
    }
    throw new Error(`Missing ${hash} page`);
  };
  const shot = async (page: Page, name: string) => {
    await page.waitForFunction(() =>
      [...document.querySelectorAll('[data-entering="true"]')].every((node) =>
        node.getAnimations({ subtree: true }).every((animation) => animation.playState !== 'running'),
      ),
    );
    await page.screenshot({ path: join(shots, `${name}.png`) });
  };
  try {
    let classroom = await pageFor('');
    let view = await waitView(classroom, (view) => !!view.lesson?.joinLink);
    const rosterResult = await classroom.evaluate(() =>
      window.board.command({
        c: 'roster.set',
        className: '统计验证',
        text: '座号 姓名\n1 甲同学\n2 乙同学\n3 丙同学\n4 丁同学',
      }),
    );
    if (!rosterResult.ok) throw new Error(rosterResult.error);
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const practice = await pageFor('practice');
    const stats = practice.getByRole('region', { name: '练习统计', exact: true });
    await practice.getByRole('region', { name: '练习题组', exact: true }).waitFor();
    await shot(practice, '00-practice-library');
    const drafts: ItemDraftInput[] = Array.from({ length: 4 }, (_, index) => ({
      kind: 'choice',
      source: 'teacher',
      problemId: `stats-${index}`,
      problemType: 'choice',
      stem: `统计题 ${index + 1}：计算 $\\frac{1}{2}+\\frac{1}{2}$`,
      options: [
        { key: 'a', text: '0' },
        { key: 'b', text: '1' },
      ],
      figureUrls: [],
      kp: index === 0 ? ['m8b-linear-function'] : [],
      difficulty: 1,
      aiGenerated: false,
      key:
        index < 2
          ? { kind: 'choice', option: 'b', answerLabel: 'B', keyStatus: 'teacher_confirmed' }
          : { kind: 'none', answerLabel: '', keyStatus: 'unconfirmed' },
    }));
    const prepared = practice;
    await prepared.evaluate(async (drafts) => {
      const name = '分数运算练习';
      const created = await window.board.command({ c: 'prepared.create', name });
      if (!created.ok) throw new Error(created.error);
      const folder = (await window.board.getView()).preparation!.folders.find((entry) => entry.name === name)!;
      const saved = await window.board.command({
        c: 'prepared.save',
        folderId: folder.id,
        revision: folder.revision,
        value: { drafts, allowChange: true, timerSeconds: null },
      });
      if (!saved.ok) throw new Error(saved.error);
    }, drafts);
    await prepared.getByRole('button', { name: '分数运算练习（4）', exact: true }).waitFor();
    await prepared.getByRole('button', { name: '开始练习', exact: true }).click();
    await practice.getByRole('heading', { name: '分数运算练习', exact: true }).waitFor();
    await shot(practice, '00-live-waiting');
    if (await practice.getByRole('button', { name: '开始练习', exact: true }).count())
      throw new Error('The running exercise can be launched again');
    await practice.getByRole('button', { name: '练习统计', exact: true }).click();
    await stats.getByText('等待学生加入', { exact: true }).waitFor();
    if (
      !(await stats.locator('footer').evaluate((footer) => {
        const style = getComputedStyle(footer);
        return (
          style.getPropertyValue('-webkit-app-region') === 'drag' &&
          style.backgroundColor === 'rgba(0, 0, 0, 0)' &&
          style.boxShadow === 'none' &&
          [...footer.querySelectorAll('button')].every(
            (button) => getComputedStyle(button).getPropertyValue('-webkit-app-region') === 'no-drag',
          )
        );
      }))
    )
      throw new Error('Statistics footer is not a flat, clickable drag surface');
    await stats.evaluate(async (element) => {
      await Promise.all(
        element
          .getAnimations({ subtree: true })
          .filter((animation) => Number.isFinite(animation.effect?.getComputedTiming().endTime))
          .map((animation) => animation.finished.catch(() => {})),
      );
    });
    const fullScreen = await stats.evaluate((dialog) => {
      const box = dialog.getBoundingClientRect();
      return (
        Math.abs(box.x) < 1 &&
        Math.abs(box.y) < 1 &&
        Math.abs(box.width - innerWidth) < 1 &&
        Math.abs(box.height - innerHeight) < 1
      );
    });
    if (!fullScreen) throw new Error('Statistics dialog does not fill its window');

    if ((await stats.getByRole('table').count()) || (await stats.getByLabel('本次练习统计', { exact: true }).count()))
      throw new Error('Zero participants rendered meaningless statistics');
    await shot(practice, '00-waiting-for-students');
    await stats.getByRole('button', { name: '查看课堂', exact: true }).click();
    await stats.getByRole('button', { name: '返回作答进度', exact: true }).click();
    const link = parseJoinLink(view.lesson!.joinLink!)!;
    await practice.getByRole('button', { name: '练习统计', exact: true }).click();
    await stats.getByText('等待学生加入', { exact: true }).waitFor();
    for (const seat of ['1', '2', '3']) {
      const ws = new WebSocket(`wss://127.0.0.1:${view.hub.port}/classroom/v1`, { rejectUnauthorized: false });
      const student = new Student(ws);
      students.push(student);
      await new Promise<void>((resolve, reject) => {
        ws.once('open', resolve);
        ws.once('error', reject);
      });
      student.send({
        type: 'join.request',
        lessonId: link.lessonId,
        body: {
          joinToken: link.joinToken,
          installId: student.installId,
          platform: 'ios',
          appVersion: '1.0.0',
          focus: 'none',
          protocols: [1],
          seat,
        },
      });
      await student.next('join.pending');
      view = await waitView(classroom, (view) => !!view.lesson?.pending.some((pending) => pending.seat === seat));
      const pendingId = view.lesson!.pending.find((pending) => pending.seat === seat)!.pendingId;
      await classroom.evaluate(
        (pendingId) => window.board.command({ c: 'join.confirm', pendingId, accept: true }),
        pendingId,
      );
      await student.next('join.accepted');
    }
    const completed = stats.locator('.exercise-submission-metrics [data-tone="completion"] dd');
    await completed.filter({ hasText: /^0 人$/ }).waitFor();
    await stats.getByText('3 人参与', { exact: true }).waitFor();
    await stats.getByRole('button', { name: '返回作答进度', exact: true }).click();
    view = await waitView(classroom, (view) => view.lesson?.items.length === 4);
    const ids = view.lesson!.items.map((item) => item.itemId);
    for (const id of ids) {
      const body: AnswerSubmitBody = {
        itemId: id,
        submissionId: randomUUID(),
        answer: { kind: 'choice', option: 'b' },
        elapsedMs: 1200,
        createdOffline: false,
      };
      students[0]!.send({ type: 'answer.submit', lessonId: link.lessonId, body });
    }
    students[1]!.send({
      type: 'answer.submit',
      lessonId: link.lessonId,
      body: {
        itemId: ids[0]!,
        submissionId: randomUUID(),
        answer: { kind: 'choice', option: 'a' },
        elapsedMs: 2400,
        createdOffline: false,
      },
    });
    await waitView(classroom, (view) => view.lesson!.items.reduce((sum, item) => sum + item.submitted, 0) === 5);
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    await shot(practice, '00-live-progress');
    await practice.getByRole('button', { name: '练习统计', exact: true }).click();
    await completed.filter({ hasText: /^1 人$/ }).waitFor();
    const before = await practice.evaluate(() => window.board.report());
    if (before?.exercises[0]?.rate !== null || before.exercises[0]?.pending !== 5 || before.exercises[0]?.missing !== 7)
      throw new Error('Open statistics expose verdicts or confuse denominator');
    const completeAlias = `学生 ${before.exercises[0].students.findIndex((student) => student.seat === '1') + 1}`;
    const wrongAlias = `学生 ${before.exercises[0].students.findIndex((student) => student.seat === '2') + 1}`;
    const unassigned = stats.locator('.exercise-submission-metrics [data-tone="unassigned"]');
    await unassigned.getByText('未参与', { exact: true }).waitFor();
    await unassigned
      .locator('dd')
      .filter({ hasText: /^1 人$/ })
      .waitFor();
    if (before.exercises[0].unassigned !== 1) throw new Error('Non-participants are not separated');
    const missingSwatch = stats.getByLabel('图表图例').getByText('未提交', { exact: true }).locator('i');
    const missingBar = stats.locator('.exercise-class-chart :is(path, rect)[fill="var(--color-missing)"]').first();
    await missingBar.waitFor({ state: 'attached' });
    const swatchColor = await missingSwatch.evaluate((node) => getComputedStyle(node).backgroundColor);
    const barColor = await missingBar.evaluate((node) => getComputedStyle(node).fill);
    if (swatchColor !== barColor)
      throw new Error(`Missing submissions use different colors in the legend and chart: ${swatchColor} / ${barColor}`);
    await practice.waitForFunction(() => document.documentElement.classList.contains('light'));
    const visualGrouping = await stats.evaluate((dialog) => {
      const cards = [...dialog.querySelectorAll('.exercise-kpi, .exercise-panel')];
      const reference = getComputedStyle(cards[0]!);
      const tiles = [...dialog.querySelectorAll('.exercise-submission-metrics > div')];
      const icons = [...dialog.querySelectorAll('.exercise-kpi-icon')];
      const segments = [...dialog.querySelectorAll('.exercise-submission-bar > span')];
      const columns = ['.exercise-overview > .exercise-kpi', '.exercise-analysis-grid > .exercise-panel'].map(
        (selector) =>
          [...dialog.querySelectorAll(selector)].map((element) => {
            const { left, right } = element.getBoundingClientRect();
            return { left, right };
          }),
      );
      return {
        surfacesMatch:
          reference.boxShadow !== 'none' &&
          cards.every((card) => {
            const style = getComputedStyle(card);
            return style.backgroundColor === reference.backgroundColor && style.boxShadow === reference.boxShadow;
          }),
        tileColors: tiles.map((tile) => getComputedStyle(tile).backgroundColor),
        iconColors: icons.map((icon) => getComputedStyle(icon).color),
        valueColors: tiles.map((tile) => getComputedStyle(tile.querySelector('dd')!).color),
        segments: segments.map((segment) => ({
          tone: segment.getAttribute('data-tone'),
          width: segment.getBoundingClientRect().width,
        })),
        overview: columns[0]!,
        analysis: columns[1]!,
      };
    });
    if (
      !visualGrouping.surfacesMatch ||
      new Set(visualGrouping.tileColors).size !== 4 ||
      new Set(visualGrouping.iconColors).size !== 5 ||
      new Set(visualGrouping.valueColors).size !== 4 ||
      visualGrouping.segments.map(({ tone }) => tone).join(',') !== 'completion,partial,missing,unassigned' ||
      visualGrouping.segments.some(({ width }) => Math.abs(width - visualGrouping.segments[0]!.width) > 1) ||
      visualGrouping.overview.length !== 2 ||
      visualGrouping.analysis.length !== 2 ||
      !visualGrouping.overview.every(
        ({ left, right }, index) =>
          Math.abs(left - visualGrouping.analysis[index]!.left) < 1 &&
          Math.abs(right - visualGrouping.analysis[index]!.right) < 1,
      )
    )
      throw new Error(`Statistics grouping or column alignment is incorrect: ${JSON.stringify(visualGrouping)}`);
    const tableInsets = await stats.getByRole('table', { name: '题目统计', exact: true }).evaluate((table) => {
      const card = table.closest('[data-slot="card"]')!.getBoundingClientRect();
      const title = table.closest('[data-slot="card"]')!.querySelector('[data-slot="card-title"]')!;
      const row = table.querySelector('tbody tr')!.getBoundingClientRect();
      return {
        title: title.getBoundingClientRect().left - card.left,
        rowLeft: row.left - card.left,
        rowRight: card.right - row.right,
      };
    });
    if (
      tableInsets.title <= 0 ||
      Math.abs(tableInsets.rowLeft - tableInsets.title) > 1 ||
      Math.abs(tableInsets.rowRight - tableInsets.title) > 1
    )
      throw new Error(`Question table does not use the card's content inset: ${JSON.stringify(tableInsets)}`);
    await shot(practice, '01-live-overview');
    await stats
      .locator('.exercise-attention')
      .getByRole('button', { name: /^第 2 题/ })
      .click();
    await stats.getByRole('heading', { name: '第 2 题', exact: true }).waitFor();
    await stats.getByRole('button', { name: '返回列表', exact: true }).click();
    await stats.getByRole('button', { name: '查看未完成', exact: true }).click();
    await stats.getByRole('tab', { name: '未完成', exact: true }).waitFor({ state: 'visible' });
    if (await stats.getByRole('button', { name: `查看学生 · ${completeAlias}`, exact: true }).count())
      throw new Error('Incomplete shortcut includes completed student');
    await stats.getByRole('tab', { name: '按题目', exact: true }).click();
    await stats.getByRole('button', { name: '收卷', exact: true }).click();
    await waitView(practice, (view) => view.lesson?.items.every((item) => item.status === 'closed') === true);
    await stats.getByText('尚无已判定结果', { exact: true }).waitFor();
    await shot(practice, '01b-collected');
    await stats.getByRole('button', { name: '查看题目 · 第 1 题', exact: true }).click();
    if (await stats.locator('.exercise-option[data-correct]').count())
      throw new Error('Question options reveal a key before reveal');
    const footer = stats.locator('.exercise-footer');
    await footer.getByRole('button', { name: '上一题', exact: true }).waitFor();
    await footer.getByRole('button', { name: '下一题', exact: true }).waitFor();
    const footerControls = await footer.evaluate((element) => {
      const mm = parseFloat(getComputedStyle(document.documentElement).getPropertyValue('--mm'));
      const buttons = [...element.querySelectorAll('[data-slot="button"]')].map((button) => ({
        size: button.getAttribute('data-size'),
        height: button.getBoundingClientRect().height,
      }));
      const tabs = element.querySelector('[data-slot="tabs-list"]');
      return {
        mm,
        buttons,
        tabs: tabs
          ? {
              size: tabs.getAttribute('data-size'),
              height: tabs.getBoundingClientRect().height,
            }
          : null,
      };
    });
    if (
      footerControls.buttons.some(
        (button) => button.size !== 'lg' || Math.abs(button.height - 36 * footerControls.mm) > 1,
      ) ||
      !footerControls.tabs ||
      footerControls.tabs.size !== 'lg' ||
      Math.abs(footerControls.tabs.height - 36 * footerControls.mm) > 1
    )
      throw new Error(`Statistics footer controls do not use the shared L size: ${JSON.stringify(footerControls)}`);
    if (await stats.locator('.exercise-question-header').getByRole('button').count())
      throw new Error('Question navigation remains in the detail card');
    await stats.getByRole('button', { name: '讲解第 1 题', exact: true }).click();
    await practice.getByRole('button', { name: '公布本题答案', exact: true }).click();
    await waitView(practice, (view) => view.lesson!.items[0]!.status === 'revealed');
    await practice.getByRole('table', { name: '作答分布', exact: true }).waitFor();
    await shot(practice, '01c-explanation');
    await practice.getByRole('button', { name: '下一题', exact: true }).click();
    await practice.getByRole('button', { name: '上一题', exact: true }).click();
    await practice.getByRole('button', { name: '返回统计', exact: true }).click();
    await stats.getByRole('heading', { name: '第 1 题', exact: true }).waitFor();
    await stats.getByRole('tab', { name: '按学生', exact: true }).click();
    await stats.getByRole('button', { name: `查看学生 · ${completeAlias}`, exact: true }).waitFor();
    if (/(甲同学|乙同学|丙同学|丁同学)/.test(await stats.innerText())) throw new Error('Names exposed on big screen');
    const browseCentered = await stats.locator('.exercise-browse').evaluate((nav) => {
      const box = nav.getBoundingClientRect();
      const footer = nav.closest('footer')!.getBoundingClientRect();
      return Math.abs(box.left + box.width / 2 - (footer.left + footer.width / 2)) < 2;
    });
    if (!browseCentered) throw new Error('Statistics browsing controls are not centered');
    await shot(practice, '02-students');
    await stats.getByRole('button', { name: '显示姓名', exact: true }).click();
    await stats.getByRole('button', { name: '查看学生 · 1 甲同学', exact: true }).waitFor();
    await stats.getByRole('button', { name: '隐藏姓名', exact: true }).click();
    await stats.getByRole('button', { name: `查看学生 · ${completeAlias}`, exact: true }).waitFor();
    await stats.getByRole('tab', { name: '未完成', exact: true }).click();
    await stats.getByRole('button', { name: `查看学生 · ${completeAlias}`, exact: true }).waitFor({ state: 'hidden' });
    await stats.getByRole('tab', { name: '有错题', exact: true }).click();
    await stats.getByRole('button', { name: `查看学生 · ${wrongAlias}`, exact: true }).click();
    await stats.getByLabel('学生详情', { exact: true }).waitFor();
    await shot(practice, '02-student-detail');
    await stats.getByRole('button', { name: '查看题目 · 第 1 题', exact: true }).click();
    await stats.getByRole('tab', { name: '答错', exact: true }).click();
    await stats.getByText(wrongAlias, { exact: true }).waitFor();
    await stats.getByRole('img', { name: '作答 B：1 人，答对', exact: true }).waitFor();
    await stats.getByRole('img', { name: '作答 A：1 人，答错', exact: true }).waitFor();
    const dimensionLinked = await stats.getByRole('tab', { name: '按学生', exact: true }).evaluate((tab) => {
      const panel = document.getElementById(tab.getAttribute('aria-controls') ?? '');
      return panel?.getAttribute('aria-labelledby') === tab.id;
    });
    if (!dimensionLinked) throw new Error('Dimension tab is not linked to its actual content');
    const surfaces = await stats.evaluate((dialog) => {
      const probe = document.createElement('div');
      probe.style.background = document.documentElement.classList.contains('dark')
        ? 'var(--card)'
        : 'var(--background)';
      dialog.append(probe);
      const surface = getComputedStyle(probe).backgroundColor;
      probe.remove();
      return [...dialog.querySelectorAll('.exercise-panel')].every((panel) => {
        const style = getComputedStyle(panel);
        return (
          style.borderTopWidth === '0px' &&
          (panel.classList.contains('exercise-overview')
            ? style.backgroundColor === 'rgba(0, 0, 0, 0)'
            : style.backgroundColor === surface)
        );
      });
    });
    if (!surfaces) throw new Error('Statistics panels use borders or a custom surface color');
    const overviewAboveDetail = await stats.evaluate(
      (dialog) =>
        dialog.querySelector('.exercise-overview')!.getBoundingClientRect().bottom <=
        dialog.querySelector('.exercise-detail')!.getBoundingClientRect().top,
    );
    if (!overviewAboveDetail) throw new Error('Overview is not above the question detail');
    const tabsLinked = await stats.getByRole('tab', { name: '答错', exact: true }).evaluate((tab) => {
      const panel = document.getElementById(tab.getAttribute('aria-controls') ?? '');
      return {
        valid: panel?.getAttribute('role') === 'tabpanel' && panel.getAttribute('aria-labelledby') === tab.id,
        tab: tab.outerHTML,
        panel: panel?.outerHTML.slice(0, 500),
        panels: [...document.querySelectorAll('[role="tabpanel"]')].map((node) => node.outerHTML.slice(0, 350)),
      };
    });
    if (!tabsLinked.valid)
      throw new Error(`Answer tab is not linked to its actual response panel: ${JSON.stringify(tabsLinked)}`);
    if ((await stats.locator('.exercise-option[data-correct]').count()) !== 1)
      throw new Error('Revealed correct option highlight missing');
    await shot(practice, '03-question-detail');
    const referenceBounds = await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#practice'))!;
      const previous = window.getBounds();
      window.setBounds({ ...previous, width: 836, height: 471 });
      return previous;
    });
    await practice.waitForFunction(() => innerWidth === 836 && innerHeight === 471);
    const coreGeometry = await stats.evaluate((dialog) => {
      const bodyElement = dialog.querySelector('.sheet-body')!;
      const body = bodyElement.getBoundingClientRect();
      return {
        body: { top: body.top, bottom: body.bottom },
        overflowX: getComputedStyle(bodyElement).overflowX,
        bodyFits: bodyElement.scrollWidth <= bodyElement.clientWidth,
        content: [
          '.exercise-question-counts',
          '.exercise-response-row',
          '.exercise-overview',
          'footer',
          '.exercise-original',
          '.exercise-responses',
        ].map((selector) => {
          const box = dialog.querySelector(selector)!.getBoundingClientRect();
          return { selector, top: box.top, bottom: box.bottom };
        }),
      };
    });
    if (coreGeometry.overflowX === 'hidden' || !coreGeometry.bodyFits)
      throw new Error(`Statistics body hides or overflows horizontally: ${JSON.stringify(coreGeometry)}`);
    if (
      !coreGeometry.content
        .filter((_, index) => index < 2 || index > 3)
        .every((box) => box.top >= coreGeometry.body.top && box.bottom <= coreGeometry.body.bottom)
    )
      throw new Error(
        `Reference viewport hides counts or filtered response below the fold: ${JSON.stringify(coreGeometry)}`,
      );
    await shot(practice, '03-reference-detail');
    for (const mode of ['light', 'dark'] as const) {
      await practice.evaluate(
        ({ mode }) => {
          localStorage.setItem('aiclass.theme.v1', mode);
          window.dispatchEvent(new StorageEvent('storage', { key: 'aiclass.theme.v1', newValue: mode }));
        },
        { mode },
      );
      await practice.waitForFunction(
        (mode) =>
          document.documentElement.classList.contains(mode) &&
          document.getAnimations().every((animation) => animation.playState !== 'running'),
        mode,
      );
      const formulaTheme = await practice
        .locator('.exercise-question-stem .math-formula')
        .first()
        .evaluate((node) => {
          const style = getComputedStyle(node);
          return { color: style.color, background: style.backgroundColor, mask: style.maskImage };
        });
      if (formulaTheme.color !== formulaTheme.background || !formulaTheme.mask.includes('data:image/svg+xml'))
        throw new Error(`Formula does not inherit ${mode} text color: ${JSON.stringify(formulaTheme)}`);
      await shot(practice, `03-reference-${mode}`);
    }
    await app.evaluate(
      ({ BrowserWindow }, bounds) =>
        BrowserWindow.getAllWindows()
          .find((window) => window.webContents.getURL().endsWith('#practice'))!
          .setBounds(bounds),
      referenceBounds,
    );
    await practice.waitForFunction((width) => innerWidth === width, referenceBounds.width);
    await footer.getByRole('button', { name: '下一题', exact: true }).click();
    await stats.getByLabel('原题', { exact: true }).getByRole('heading', { name: '第 2 题', exact: true }).waitFor();
    await footer.getByRole('button', { name: '上一题', exact: true }).click();
    await stats.getByRole('tab', { name: '答错', exact: true }).click();
    await stats.getByRole('button', { name: '返回学生', exact: true }).click();
    const studentSummary = stats.getByRole('region', { name: '学生概况', exact: true });
    await studentSummary.getByRole('heading', { name: wrongAlias, exact: true }).waitFor();
    await studentSummary.getByText('1/4 题', { exact: true }).waitFor();
    await stats.getByRole('button', { name: '返回列表', exact: true }).click();
    if ((await stats.getByRole('tab', { name: '有错题', exact: true }).getAttribute('aria-selected')) !== 'true')
      throw new Error('Back lost student filter');
    await stats.getByRole('button', { name: `查看学生 · ${wrongAlias}`, exact: true }).click();
    await stats.getByRole('button', { name: '查看题目 · 第 1 题', exact: true }).click();
    await practice.evaluate((itemId) => window.board.command({ c: 'item.reveal', itemId, countLate: [] }), ids[1]!);
    await stats.locator('.exercise-kpi-accuracy').getByText('67%', { exact: true }).waitFor();
    const updated = (await practice.evaluate(() => window.board.report()))!.exercises[0]!;
    if (updated.right !== 2 || updated.wrong !== 1 || updated.pending !== 2 || updated.missing !== 7)
      throw new Error('Live statistics not consistent');
    await stats.getByRole('tab', { name: '按题目', exact: true }).click();
    await stats.getByRole('button', { name: '更多', exact: true }).click();
    await practice.getByRole('button', { name: '错题优先', exact: true }).click();
    const orderBefore = await stats
      .locator('[data-question-id]')
      .evaluateAll((rows) => rows.map((row) => row.getAttribute('data-question-id')));
    await practice.evaluate(
      (itemId) =>
        window.board.command({
          c: 'item.correct',
          itemId,
          key: { kind: 'choice', option: 'a', answerLabel: 'A', keyStatus: 'teacher_confirmed' },
        }),
      ids[1]!,
    );
    await stats.locator('.exercise-kpi-accuracy').getByText('33%', { exact: true }).waitFor();
    const orderAfter = await stats
      .locator('[data-question-id]')
      .evaluateAll((rows) => rows.map((row) => row.getAttribute('data-question-id')));
    if (JSON.stringify(orderBefore) !== JSON.stringify(orderAfter))
      throw new Error('Live verdict update moved question targets');
    await practice.evaluate(
      (itemId) =>
        window.board.command({
          c: 'item.correct',
          itemId,
          key: { kind: 'choice', option: 'b', answerLabel: 'B', keyStatus: 'teacher_confirmed' },
        }),
      ids[1]!,
    );
    await stats.locator('.exercise-kpi-accuracy').getByText('67%', { exact: true }).waitFor();
    await shot(practice, '03b-question-comparison');
    await stats.getByRole('tab', { name: '按知识点', exact: true }).click();
    await stats.getByRole('button', { name: '查看题目 · 一次函数', exact: true }).waitFor();
    await stats.getByRole('tab', { name: '按题目', exact: true }).focus();
    await stats.getByRole('tab', { name: '按题目', exact: true }).press('ArrowRight');
    await stats.getByRole('table', { name: '学生统计', exact: true }).waitFor();
    await stats.getByRole('tab', { name: '按学生', exact: true }).press('ArrowRight');
    await stats.getByRole('table', { name: '知识点统计', exact: true }).waitFor();
    await shot(practice, '04-knowledge');
    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#practice'))!;
      window.setBounds({ ...window.getBounds(), width: 900, height: 480 });
    });
    await practice.waitForFunction(() => innerWidth === 900);
    await practice.waitForFunction(() =>
      [...document.querySelectorAll('.exercise-statistics footer button')].every((button) => {
        const box = button.getBoundingClientRect();
        return box.x >= 0 && box.right <= innerWidth && box.y >= 0 && box.bottom <= innerHeight;
      }),
    );
    const controls = await stats.locator('footer').evaluate((footer) =>
      [...footer.querySelectorAll('button')].every((button) => {
        const box = button.getBoundingClientRect();
        return (
          (button.getAttribute('data-slot') !== 'button' || button.getAttribute('data-size') === 'lg') &&
          box.x >= 0 &&
          box.right <= innerWidth &&
          box.y >= 0 &&
          box.bottom <= innerHeight
        );
      }),
    );
    if (!controls || (await stats.getByRole('button', { name: /^(收起|窗口)$/ }).count()) !== 2)
      throw new Error('Statistics footer violates window rules');
    await shot(practice, '05-small-statistics');
    await app.evaluate(({ BrowserWindow }) => {
      const window = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#practice'))!;
      window.setBounds({ ...window.getBounds(), width: 390, height: 740 });
    });
    await practice.waitForFunction(() => innerWidth === 390);
    const narrowFooter = await stats.locator('footer').evaluate((footer) =>
      [...footer.querySelectorAll('button')].every((button) => {
        const box = button.getBoundingClientRect();
        return box.x >= 0 && box.right <= innerWidth && box.y >= 0 && box.bottom <= innerHeight;
      }),
    );
    if (!narrowFooter) throw new Error('Narrow statistics footer clips controls');
    await shot(practice, '05b-narrow-statistics');

    await practice.evaluate(
      (draft) => window.board.command({ c: 'items.open', drafts: [draft], allowChange: true, timerSeconds: null }),
      drafts[0]!,
    );
    await waitView(practice, (view) => view.lesson?.items.length === 5);
    await practice.getByRole('button', { name: '练习统计', exact: true }).click();
    const exerciseSwitch = stats.locator('.exercise-footer').getByRole('button', { name: '切换练习', exact: true });
    await exerciseSwitch.waitFor();
    await exerciseSwitch.click();
    await practice
      .getByRole('dialog', { name: '选择练习', exact: true })
      .getByRole('button', { name: /^分数运算练习/ })
      .click();
    await stats.getByLabel('本次练习统计', { exact: true }).getByText('67%', { exact: true }).waitFor();
    await shot(practice, '06-switch-exercise');
    for (const student of students) student.ws.close();
    await app.close();
    app = await launch();
    for (const page of app.windows()) observe(page);
    app.on('window', observe);
    classroom = await pageFor('');
    await waitView(classroom, (view) => view.lesson?.lessonId === link.lessonId);
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const restoredPractice = await pageFor('practice');
    await restoredPractice.getByRole('button', { name: /^(查看统计|练习统计)$/ }).click();
    const restoredStats = restoredPractice.getByRole('region', { name: '练习统计', exact: true });
    await restoredStats.getByRole('button', { name: '切换练习', exact: true }).click();
    await restoredPractice
      .getByRole('dialog', { name: '选择练习', exact: true })
      .getByRole('button', { name: /^分数运算练习/ })
      .click();
    await restoredStats.getByLabel('本次练习统计', { exact: true }).getByText('67%', { exact: true }).waitFor();
    const restored = (await restoredPractice.evaluate(() => window.board.report()))!.exercises[0]!;
    if (restored.id !== updated.id || restored.right !== 2 || restored.wrong !== 1 || restored.missing !== 7)
      throw new Error('Statistics changed after restart');
    await shot(restoredPractice, '06-restored-statistics');
    await restoredPractice.evaluate(() => window.board.command({ c: 'lesson.end' }));
    await restoredStats.getByRole('heading', { name: '第 2 次练习', exact: true }).waitFor();
    await restoredStats.getByRole('button', { name: '切换练习', exact: true }).click();
    await restoredPractice
      .getByRole('dialog', { name: '选择练习', exact: true })
      .getByRole('button', { name: /^分数运算练习/ })
      .click();
    await restoredStats.getByLabel('本次练习统计', { exact: true }).getByText('67%', { exact: true }).waitFor();
    await shot(restoredPractice, '07-ended-statistics');
    await restoredPractice.evaluate(() => window.board.command({ c: 'lesson.start', title: '长内容验证' }));
    const nextView = await waitView(
      restoredPractice,
      (current) => !!current.lesson && current.lesson.lessonId !== link.lessonId && !current.lesson.ended,
    );
    await restoredPractice.getByRole('region', { name: '练习题组', exact: true }).waitFor();
    const nextLink = parseJoinLink(nextView.lesson!.joinLink!)!;
    const ws = new WebSocket(`wss://127.0.0.1:${nextView.hub.port}/classroom/v1`, { rejectUnauthorized: false });
    const nextStudent = new Student(ws);
    students.push(nextStudent);
    await new Promise<void>((resolve, reject) => {
      ws.once('open', resolve);
      ws.once('error', reject);
    });
    nextStudent.send({
      type: 'join.request',
      lessonId: nextLink.lessonId,
      body: {
        joinToken: nextLink.joinToken,
        installId: nextStudent.installId,
        platform: 'ios',
        appVersion: '1.0.0',
        focus: 'none',
        protocols: [1],
        seat: '1',
      },
    });
    await nextStudent.next('join.pending');
    const pending = await waitView(restoredPractice, (current) => !!current.lesson?.pending.length);
    await restoredPractice.evaluate(
      (pendingId) => window.board.command({ c: 'join.confirm', pendingId, accept: true }),
      pending.lesson!.pending[0]!.pendingId,
    );
    await nextStudent.next('join.accepted');
    const png = await app.evaluate(({ nativeImage }) => {
      const data = Buffer.alloc(480 * 1600 * 4, 255);
      for (let y = 0; y < 1600; y++)
        for (let x = 0; x < 480; x++) {
          const value = y % 100 < 12 && x > 30 && x < 450 ? 80 : 240;
          const offset = (y * 480 + x) * 4;
          data[offset] = value;
          data[offset + 1] = value;
          data[offset + 2] = value;
        }
      return [...nativeImage.createFromBitmap(data, { width: 480, height: 1600 }).toPNG()];
    });
    const figureUrl = new FileStore(join(root, 'hub')).put(Buffer.from(png), 'png');
    const manyDrafts = Array.from({ length: 100 }, (_, index) => ({
      ...drafts[0]!,
      stem: index === 0 || index === 99 ? '' : `第${index + 1}题：` + drafts[0]!.stem.repeat(8),
      figureUrls: index === 0 || index === 99 ? [figureUrl] : [],
    }));
    await restoredPractice.evaluate(
      (drafts) => window.board.command({ c: 'items.open', drafts, allowChange: true, timerSeconds: null }),
      manyDrafts,
    );
    await waitView(restoredPractice, (current) => current.lesson?.items.length === 100);
    await restoredPractice.getByRole('button', { name: '练习统计', exact: true }).click();
    await restoredStats.getByRole('table', { name: '题目统计', exact: true }).waitFor();
    if ((await restoredStats.locator('[data-question-id]').count()) !== 100)
      throw new Error('Long list lost questions');
    await restoredStats.locator('[data-question-id]').first().scrollIntoViewIfNeeded();
    await restoredStats.getByRole('img', { name: '第 1 题缩略图', exact: true }).waitFor();
    if (await restoredStats.getByRole('img', { name: '第 100 题缩略图', exact: true }).count())
      throw new Error('Offscreen image eagerly loaded');
    await restoredStats.getByRole('button', { name: '查看题目 · 第 100 题', exact: true }).click();
    const image = restoredStats.getByRole('img', { name: '第 100 题配图 1', exact: true });
    await image.waitFor();
    const ratio = await image.evaluate((img) => {
      const box = img.getBoundingClientRect();
      return box.height / box.width;
    });
    if (Math.abs(ratio - 1600 / 480) > 0.01) throw new Error('Long image distorted');
    if ((await restoredStats.locator('.sheet-body').evaluate((body) => body.scrollTop)) > 1)
      throw new Error('Question detail did not start at top');
    const leftPane = restoredStats.getByRole('region', { name: '原题', exact: true });
    const rightPane = restoredStats.getByRole('region', { name: '作答详情', exact: true });
    const paneScroll = await rightPane.evaluate((pane) => pane.scrollTop);
    await leftPane.hover();
    await restoredPractice.mouse.wheel(0, 380);
    await restoredPractice.waitForFunction(() => document.querySelector('.exercise-original')!.scrollTop > 100);
    if ((await rightPane.evaluate((pane) => pane.scrollTop)) !== paneScroll)
      throw new Error('Scrolling the original question also scrolled answers');
    await rightPane
      .getByRole('button', { name: /^查看学生/ })
      .first()
      .click();
    const summary = restoredStats.getByRole('region', { name: '学生概况', exact: true });
    const answers = restoredStats.getByRole('region', { name: '逐题作答', exact: true });
    await answers.hover();
    await restoredPractice.mouse.wheel(0, 400);
    await restoredPractice.waitForFunction(() => document.querySelector('[aria-label="逐题作答"]')!.scrollTop > 100);
    if ((await summary.evaluate((pane) => pane.scrollTop)) !== 0)
      throw new Error('Scrolling individual answers also scrolled the student summary');
    await shot(restoredPractice, '08a-student-split');
    await restoredStats.getByRole('button', { name: '返回题目', exact: true }).click();
    await restoredPractice.waitForFunction(() => document.querySelector('.exercise-original')!.scrollTop > 100);
    await shot(restoredPractice, '08-long-image-detail');
    await restoredStats.getByRole('button', { name: '返回列表', exact: true }).click();
    if ((await restoredStats.locator('.sheet-body').evaluate((body) => body.scrollTop)) < 1)
      throw new Error('Back lost list scroll position');
    const restoredFocusId = await restoredPractice.evaluate(() => document.activeElement?.id);
    if (
      restoredFocusId !==
      (await restoredStats.getByRole('button', { name: '查看题目 · 第 100 题', exact: true }).getAttribute('id'))
    )
      throw new Error('Back lost question keyboard focus');
    await shot(restoredPractice, '08b-long-list-return');
    if (errors.length) throw new Error(errors.join('\n'));
    console.log(
      'exercise counts, question/student/knowledge dimensions, live updates, privacy, review, small viewport and ended access: passed',
    );
  } catch (error) {
    if (errors.length) console.error(errors.join('\n'));
    for (const page of app.windows())
      if (page.url().endsWith('#practice')) await page.screenshot({ path: join(shots, 'failure.png') });
    throw error;
  } finally {
    for (const student of students) student.ws.close();
    await app.close();
    rmSync(root, { recursive: true, force: true });
  }
}
main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
