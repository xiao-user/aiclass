import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { createReadStream } from 'node:fs';
import { mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { basename, join, resolve } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import { chromium, type Browser, type Page } from 'playwright-core';
import WebSocket from 'ws';
import { parseJoinLink } from '../src/main/hub/net/join-link';
import type { BoardCommand, ItemDraftInput } from '../src/shared/commands';
import { Student, waitView } from './classroom-fixture';

async function pageFor(browser: Browser, hash: string): Promise<Page> {
  for (let i = 0; i < 200; i++) {
    const page = browser
      .contexts()
      .flatMap((context) => context.pages())
      .find((candidate) => {
        const url = URL.parse(candidate.url());
        return (
          url?.protocol === 'app:' && url.hostname === 'board' && url.pathname === '/index.html' && url.hash === hash
        );
      });
    if (page) {
      await page.waitForFunction(() => window.board !== undefined);
      return page;
    }
    await sleep(50);
  }
  throw new Error(`Missing packaged window: ${hash || 'classroom'}`);
}

async function command(page: Page, value: BoardCommand): Promise<void> {
  const result = await page.evaluate((value) => window.board.command(value), value);
  if (!result.ok) throw new Error(`${value.c}: ${result.error}`);
}

async function verifyLesson(classroom: Page, browser: Browser, output: string): Promise<void> {
  const view = await waitView(classroom, (view) => !!view.lesson?.joinLink);
  const link = parseJoinLink(view.lesson!.joinLink!)!;
  assert.equal(view.lesson?.items.length, 0, 'Expected an isolated classroom profile');
  await command(classroom, { c: 'roster.set', className: '发布验证', text: '座号 姓名\n1 测试学生' });
  const ws = new WebSocket(`wss://127.0.0.1:${view.hub.port}/classroom/v1`, {
    rejectUnauthorized: false,
    handshakeTimeout: 5_000,
  });
  const student = new Student(ws);
  try {
    await once(ws, 'open');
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
        seat: '1',
      },
    });
    await student.next('join.pending');
    const joined = await waitView(classroom, (state) => !!state.lesson?.pending[0]);
    await command(classroom, { c: 'join.confirm', pendingId: joined.lesson!.pending[0]!.pendingId, accept: true });
    await student.next('join.accepted');

    const name = '发布验证练习';
    const draft: ItemDraftInput = {
      problemId: 'release-check',
      kind: 'choice',
      source: 'teacher',
      problemType: 'choice',
      stem: '1 + 1 = ?',
      options: [
        { key: 'a', text: '1' },
        { key: 'b', text: '2' },
      ],
      figureUrls: [],
      kp: [],
      difficulty: 1,
      aiGenerated: false,
      key: { kind: 'choice', option: 'b', answerLabel: 'B. 2', keyStatus: 'teacher_confirmed' },
    };
    await command(classroom, { c: 'prepared.create', name });
    const prepared = await waitView(classroom, (state) => !!state.preparation?.folders.some((f) => f.name === name));
    const folder = prepared.preparation!.folders.find((f) => f.name === name)!;
    await command(classroom, {
      c: 'prepared.save',
      folderId: folder.id,
      revision: folder.revision,
      value: { drafts: [draft], allowChange: true, timerSeconds: null },
    });

    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const practice = await pageFor(browser, '#practice');
    await practice.getByRole('button', { name: '发布验证练习（1）', exact: true }).click();
    await practice.getByRole('button', { name: '开始练习', exact: true }).click();
    const opened = await student.next('item.opened');
    const { itemId } = opened.body.item;
    student.send({
      type: 'answer.submit',
      lessonId: link.lessonId,
      body: {
        itemId,
        submissionId: randomUUID(),
        answer: { kind: 'choice', option: 'b' },
        elapsedMs: 1_200,
        createdOffline: false,
      },
    });
    assert.equal((await student.next('answer.ack')).body.status, 'accepted');

    await practice.getByRole('button', { name: '收卷', exact: true }).click();
    await student.next('item.closed');
    const stats = practice.getByRole('region', { name: '练习统计', exact: true });
    await stats.getByText('已收卷', { exact: true }).waitFor();
    await stats.getByRole('button', { name: '查看题目 · 第 1 题', exact: true }).click();
    await stats.getByRole('heading', { name: '第 1 题', exact: true }).waitFor();
    await command(practice, { c: 'item.reveal', itemId, countLate: [] });
    const reveal = await student.next('item.revealed');
    assert.equal(reveal.body.itemId, itemId);
    await stats.getByText('100%', { exact: true }).first().waitFor();
    await practice.screenshot({ path: join(output, 'question-statistics.png') });
  } finally {
    ws.terminate();
  }
}

async function sha256(path: string): Promise<string> {
  const hash = createHash('sha256');
  for await (const chunk of createReadStream(path)) hash.update(chunk as Buffer);
  return hash.digest('hex');
}

async function debugEndpoint(profile: string): Promise<string> {
  for (let i = 0; i < 200; i++) {
    const port = await readFile(join(profile, 'DevToolsActivePort'), 'utf8').catch(() => '');
    const first = port.split(/\r?\n/)[0]!;
    if (/^\d+$/.test(first)) return `http://127.0.0.1:${first}`;
    await sleep(50);
  }
  throw new Error('The packaged application did not expose a local test browser endpoint');
}

async function main(): Promise<void> {
  const [executable, asar, evidenceDir, installer] = process.argv.slice(2);
  if (!executable || !asar || !evidenceDir)
    throw new Error('Usage: release.e2e.ts <packaged executable> <app.asar> <evidence directory> [installer]');
  const output = resolve(evidenceDir);
  await mkdir(output, { recursive: true });
  const root = await mkdtemp(join(tmpdir(), 'aiclass-release-'));
  const profile = join(root, 'profile');
  const child = spawn(
    resolve(executable),
    [
      `--user-data-dir=${profile}`,
      '--local-classroom',
      '--remote-debugging-port=0',
      '--remote-debugging-address=127.0.0.1',
      ...(process.platform === 'darwin' ? ['--use-mock-keychain'] : []),
    ],
    { stdio: ['ignore', 'inherit', 'inherit'] },
  );
  const exited = once(child, 'exit');
  let browser: Browser | undefined;
  let classroom: Page | undefined;
  try {
    const address = await Promise.race([
      debugEndpoint(profile),
      exited.then(([code]) => {
        throw new Error(`Packaged application exited before connecting: ${String(code)}`);
      }),
    ]);
    browser = await chromium.connectOverCDP(address, { timeout: 10_000 });
    const errors: string[] = [];
    const observe = (page: Page) => page.on('pageerror', (error) => errors.push(error.message));
    for (const context of browser.contexts()) {
      context.pages().forEach(observe);
      context.on('page', observe);
      context.setDefaultTimeout(10_000);
    }
    classroom = await pageFor(browser, '');
    await verifyLesson(classroom, browser, output);
    assert.deepEqual(errors, []);
    await command(classroom, { c: 'lesson.end' });
    await command(classroom, { c: 'app.quit' });
    const [code] = await Promise.race([exited, sleep(10_000, [null], { ref: false })]);
    assert.equal(code, 0, 'The packaged application did not exit normally');
    await writeFile(
      join(output, 'candidate.json'),
      JSON.stringify(
        {
          commit: process.env['CI_COMMIT_SHA'] ?? process.env['GITHUB_SHA'],
          platform: process.platform,
          arch: process.arch,
          appAsar: { name: basename(asar), sha256: await sha256(asar) },
          ...(installer ? { installer: { name: basename(installer), sha256: await sha256(installer) } } : {}),
          classroom: 'passed',
        },
        null,
        2,
      ) + '\n',
    );
    console.log('Packaged classroom: publish, submit, collect, review and exit passed');
  } finally {
    if (child.pid !== undefined && child.exitCode === null && child.signalCode === null) {
      const quit = classroom
        ?.evaluate(async () => {
          await window.board.command({ c: 'lesson.end' });
          await window.board.command({ c: 'app.quit' });
        })
        .catch(() => {});
      if (quit) await Promise.race([quit, sleep(2_000, undefined, { ref: false })]);
      if (await Promise.race([exited.then(() => false), sleep(2_000, true, { ref: false })])) {
        child.kill('SIGKILL');
        await exited;
      }
    }
    await browser?.close();
    await rm(root, { recursive: true, force: true, maxRetries: 5 });
  }
}

void main().catch((error: unknown) => {
  console.error(error);
  process.exitCode = 1;
});
