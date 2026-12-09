import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { mkdir, mkdtemp, readFile, readdir, rm, writeFile } from 'node:fs/promises';
import { request } from 'node:http';
import { createServer, get, request as httpsRequest } from 'node:https';
import { connect, type AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';
import type { ElectronApplication } from 'playwright-core';
import { generate } from 'selfsigned';
import WebSocket from 'ws';
import { startCloudClassroom } from '../src/main/hub/cloud';
import { FileStore } from '../src/main/hub/store/file-store';
import type { ItemDraftInput } from '../src/shared/commands';
import { Student, waitView } from './classroom-fixture';
import { launchBoard } from './launch-board';

async function main(): Promise<void> {
  const output = resolve(process.argv[2] ?? join(tmpdir(), 'aiclass-cloud-board'));
  const errors: string[] = [];
  const token = randomUUID().replaceAll('-', '');
  let app: ElectronApplication | undefined;
  let hub: Awaited<ReturnType<typeof startCloudClassroom>> | undefined;
  let student: Student | undefined;
  let otherStudent: Student | undefined;
  const ca = await generate([{ name: 'commonName', value: 'AIClass classroom test root' }], {
    keyType: 'ec',
    curve: 'P-256',
    algorithm: 'sha256',
    extensions: [
      { name: 'basicConstraints', cA: true, critical: true },
      { name: 'keyUsage', keyCertSign: true, cRLSign: true, critical: true },
    ],
  });
  const leaf = await generate([{ name: 'commonName', value: '127.0.0.1' }], {
    keyType: 'ec',
    curve: 'P-256',
    algorithm: 'sha256',
    ca: { key: ca.private, cert: ca.cert },
    extensions: [
      { name: 'subjectAltName', altNames: [{ type: 7, ip: '127.0.0.1' }] },
      { name: 'extKeyUsage', serverAuth: true },
    ],
  });
  const proxy = createServer({ key: leaf.private, cert: leaf.cert }, (incoming, outgoing) => {
    if (!hub) {
      incoming.resume();
      outgoing.writeHead(503).end();
      return;
    }
    const upstream = request(
      {
        hostname: '127.0.0.1',
        port: hub.port,
        path: incoming.url,
        method: incoming.method,
        headers: incoming.headers,
      },
      (response) => {
        outgoing.writeHead(response.statusCode ?? 502, response.headers);
        response.pipe(outgoing);
      },
    );
    upstream.on('error', () => outgoing.destroy());
    outgoing.on('close', () => upstream.destroy());
    incoming.pipe(upstream);
  });
  proxy.on('upgrade', (incoming, socket, head) => {
    if (!hub) {
      socket.destroy();
      return;
    }
    const upstream = connect(hub.port, '127.0.0.1', () => {
      const headers: string[] = [];
      for (let i = 0; i < incoming.rawHeaders.length; i += 2)
        headers.push(`${incoming.rawHeaders[i]}: ${incoming.rawHeaders[i + 1]}`);
      upstream.write(`GET ${incoming.url} HTTP/1.1\r\n${headers.join('\r\n')}\r\n\r\n`);
      upstream.write(head);
      socket.pipe(upstream).pipe(socket);
    });
    upstream.on('error', () => socket.destroy());
    upstream.on('close', () => socket.destroy());
    socket.on('error', () => upstream.destroy());
    socket.on('close', () => upstream.destroy());
  });

  async function pageFor(instance: ElectronApplication, hash = '') {
    for (let i = 0; i < 200; i++) {
      const page = instance.windows().find((candidate) => candidate.url() && new URL(candidate.url()).hash === hash);
      if (page) {
        await page.waitForFunction(() => Boolean(window.board));
        return page;
      }
      await sleep(50);
    }
    throw new Error(`Missing window ${hash}`);
  }

  const root = await mkdtemp(join(tmpdir(), 'aiclass-cloud-board-'));
  try {
    await mkdir(output, { recursive: true });
    const caPath = join(root, 'ca.pem');
    await writeFile(caPath, ca.cert);
    proxy.listen(0, '127.0.0.1');
    await once(proxy, 'listening');
    const origin = `https://127.0.0.1:${(proxy.address() as AddressInfo).port}`;
    const cloudOptions = {
      root: join(root, 'server'),
      origin,
      teacherToken: token,
      storageKey: Buffer.alloc(32, 5),
      port: 0,
    };
    const launch = async (name: string) => {
      const instance = await launchBoard({
        args: ['.', `--user-data-dir=${join(root, name, 'profile')}`],
        cwd: resolve(import.meta.dirname, '..'),
        env: {
          ...process.env,
          AICLASS_HEADLESS: '1',
          AICLASS_DATA_DIR: join(root, name, 'board'),
          AICLASS_CLASSROOM_ORIGIN: origin,
          AICLASS_CLASSROOM_TEACHER_TOKEN: token,
          NODE_EXTRA_CA_CERTS: caPath,
        },
      });
      for (const page of instance.windows()) page.on('pageerror', (error) => errors.push(error.message));
      instance.on('window', (page) => page.on('pageerror', (error) => errors.push(error.message)));
      return instance;
    };
    app = await launch('teacher-a');
    let classroom = await pageFor(app);
    await classroom.getByText('云课堂连接中断', { exact: true }).waitFor();
    assert.equal((await classroom.evaluate(() => window.board.getView())).lesson, null);
    const refused = await classroom.evaluate(() => window.board.command({ c: 'lesson.start', title: '离线课' }));
    assert.equal(refused.ok, false);
    hub = await startCloudClassroom(cloudOptions);
    await classroom.getByText('云课堂', { exact: true }).waitFor();
    await classroom.getByRole('button', { name: '补充学生', exact: true }).click();
    await classroom.getByLabel('学生姓名').fill('模拟学生\n另一名模拟学生');
    await classroom.getByRole('button', { name: '添加 2 人', exact: true }).click();
    await classroom.getByLabel('这节课的名字（可不填）').fill('云课堂演练');
    await classroom.getByRole('button', { name: '上课', exact: true }).click();
    const started = await waitView(classroom, (view) => !!view.lesson?.joinLink);
    assert.equal(started.hub.port, 0);
    assert(!JSON.stringify(started).includes(token));
    const invite = new URL(started.lesson!.joinLink!);
    assert.equal(invite.searchParams.get('o'), origin);
    assert.equal(invite.searchParams.get('v'), '2');
    const lessonId = started.lesson!.lessonId;
    async function joinStudent(seat: string) {
      const ws = new WebSocket(`${origin.replace('https:', 'wss:')}/classroom/v1`, { ca: ca.cert });
      const learner = new Student(ws);
      try {
        await once(ws, 'open');
        learner.send({
          type: 'join.request',
          lessonId,
          body: {
            joinToken: invite.searchParams.get('t')!,
            installId: learner.installId,
            platform: 'ios',
            appVersion: '1.0.0',
            focus: 'none',
            protocols: [1],
            seat,
          },
        });
        await learner.next('join.pending');
        const pending = classroom.getByRole('region', { name: '待确认入班' });
        await pending.getByRole('button', { name: '确认', exact: true }).click();
        const joined = await learner.next('join.accepted');
        return { learner, joined };
      } catch (error) {
        ws.terminate();
        throw error;
      }
    }
    const firstStudent = await joinStudent('1');
    student = firstStudent.learner;
    const joined = firstStudent.joined;
    const secondStudent = await joinStudent('2');
    otherStudent = secondStudent.learner;
    await classroom.screenshot({ path: join(output, '01-cloud-classroom.png') });

    const png = Buffer.from(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jZXsAAAAASUVORK5CYII=',
      'base64',
    );
    const figure = await new FileStore(join(root, 'teacher-a', 'board')).putAsync(png, 'png');
    const draft: ItemDraftInput = {
      kind: 'choice',
      source: 'teacher',
      problemId: 'cloud-ui-test',
      problemType: 'choice',
      stem: '计算 1 + 1',
      options: [
        { key: 'a', text: '1' },
        { key: 'b', text: '2' },
      ],
      figureUrls: [figure],
      kp: [],
      difficulty: 1,
      aiGenerated: false,
      key: { kind: 'choice', option: 'b', answerLabel: '2', keyStatus: 'teacher_confirmed' },
    };
    const name = '云课堂题组';
    await classroom.getByRole('button', { name: '练习', exact: true }).click();
    const practice = await pageFor(app, '#practice');
    await practice.evaluate(
      async ({ name, draft }) => {
        const created = await window.board.command({ c: 'prepared.create', name });
        if (!created.ok) throw new Error(created.error);
        const folder = (await window.board.getView()).preparation!.folders.find((entry) => entry.name === name)!;
        const saved = await window.board.command({
          c: 'prepared.save',
          folderId: folder.id,
          revision: folder.revision,
          value: { drafts: [draft], allowChange: true, timerSeconds: null },
        });
        if (!saved.ok) throw new Error(saved.error);
      },
      { name, draft },
    );
    await practice.getByRole('button', { name: '开始练习', exact: true }).click();
    const opened = await student.next('item.opened');
    assert(!JSON.stringify(opened).includes('answerLabel'));
    assert.equal(opened.body.item.problem.figures?.[0]?.url, figure);
    assert.deepEqual((await hub.files.getAsync(figure))?.bytes, png);
    async function download(headers: Record<string, string>, url = figure) {
      return new Promise<{ status: number | undefined; bytes: Buffer; cache: string | undefined }>(
        (resolve, reject) => {
          get(new URL(url, origin), { ca: ca.cert, headers }, (response) => {
            const chunks: Buffer[] = [];
            response.on('data', (chunk: Buffer) => chunks.push(chunk));
            response.on('end', () =>
              resolve({
                status: response.statusCode,
                bytes: Buffer.concat(chunks),
                cache: response.headers['cache-control'],
              }),
            );
            response.on('error', reject);
          }).on('error', reject);
        },
      );
    }
    assert.equal((await download({})).status, 401);
    assert.deepEqual(await download({ authorization: `Bearer ${joined.body.httpToken}` }), {
      status: 200,
      bytes: png,
      cache: 'private, max-age=86400',
    });
    const itemId = opened.body.item.itemId;
    await classroom.getByRole('button', { name: /^1 号座位/ }).click();
    const viewing = await student.next('view.started');
    assert.equal(hub.lesson?.views.get(viewing.body.viewId), joined.body.studentRef);
    student.send({ type: 'resume', lessonId, body: { lastRev: viewing.rev } });
    assert.equal((await student.next('snapshot')).body.viewId, viewing.body.viewId);
    otherStudent.send({ type: 'resume', lessonId, body: { lastRev: 0 } });
    assert.equal((await otherStudent.next('snapshot')).body.viewId, undefined);
    const workUrl = new URL('/classroom/v1/teacher?work=00000000-0000-4000-8000-000000000000', origin);
    for (const headers of [{}, { authorization: `Bearer ${joined.body.httpToken}` }]) {
      const status = await new Promise<number | undefined>((resolve, reject) => {
        get(workUrl, { ca: ca.cert, headers }, (response) => {
          response.resume();
          resolve(response.statusCode);
        }).on('error', reject);
      });
      assert.equal(status, 401);
    }
    const work = {
      type: 'view.frame' as const,
      lessonId,
      body: {
        viewId: viewing.body.viewId,
        itemId,
        ink: [{ op: 'add' as const, strokeId: 'first', color: 0xff123456, width: 3, points: [0, 0, 1, 20, 20, 1] }],
      },
    };
    student.send({ ...work, body: { ...work.body, viewId: 'view_wrong' } });
    await classroom.getByText('等待学生作答…', { exact: true }).waitFor();
    student.send(work);
    const ink = classroom.getByRole('img', { name: '看作答' });
    const strokePath = ink.locator('path[stroke="#123456"]');
    await strokePath.waitFor({ state: 'attached' });
    await classroom.screenshot({ path: join(output, '03-cloud-student-work.png') });
    await classroom.getByRole('dialog').getByRole('button', { name: '关闭', exact: true }).click();
    await student.next('view.stopped');
    assert.equal(hub.lesson?.views.size, 0);
    await classroom.getByRole('button', { name: /^2 号座位/ }).click();
    const secondView = await otherStudent.next('view.started');
    student.send({ ...work, body: { ...work.body, viewId: secondView.body.viewId } });
    otherStudent.send({
      ...work,
      body: {
        ...work.body,
        viewId: secondView.body.viewId,
        ink: [{ op: 'add', strokeId: 'second', color: 0xffaabbcc, width: 3, points: [2, 2, 1, 30, 30, 1] }],
      },
    });
    await ink.locator('path[stroke="#aabbcc"]').waitFor({ state: 'attached' });
    assert.equal(await strokePath.count(), 0);
    await classroom.getByRole('dialog').getByRole('button', { name: '关闭', exact: true }).click();
    await otherStudent.next('view.stopped');
    const expiredTicket = randomUUID();
    const body = JSON.stringify({ c: 'view.start', ref: joined.body.studentRef });
    const expiredUrl = new URL(`/classroom/v1/teacher?work=${expiredTicket}&lesson=${lessonId}`, origin);
    const startedStatus = await new Promise<number | undefined>((resolve, reject) => {
      httpsRequest(
        expiredUrl,
        {
          ca: ca.cert,
          method: 'POST',
          headers: { authorization: `Bearer ${token}`, 'content-length': Buffer.byteLength(body) },
        },
        (response) => {
          response.resume();
          resolve(response.statusCode);
        },
      )
        .on('error', reject)
        .end(body);
    });
    assert.equal(startedStatus, 200);
    const expiringView = hub.lesson?.views.keys().next().value;
    assert(expiringView);
    const notified = () =>
      student!.frames.some((frame) => frame.type === 'view.stopped' && frame.body.viewId === expiringView);
    for (let i = 0; i < 100 && !notified(); i++) await sleep(100);
    assert.equal(hub.lesson?.views.size, 0);
    assert(notified());
    assert(
      !(await readFile(join(cloudOptions.root, 'lessons', lessonId, 'events.jsonl'), 'utf8')).includes('"strokeId"'),
    );
    const submissionId = randomUUID();
    student.send({
      type: 'answer.submit',
      lessonId,
      body: { itemId, submissionId, answer: { kind: 'choice', option: 'b' }, elapsedMs: 1200, createdOffline: false },
    });
    assert.equal((await student.next('answer.ack')).body.status, 'accepted');
    await practice.getByRole('button', { name: '收卷', exact: true }).click();
    await practice.getByRole('button', { name: '开始讲解', exact: true }).click();
    await practice.getByRole('button', { name: '公布本题答案', exact: true }).click();
    await waitView(practice, (view) => view.lesson?.items[0]?.status === 'revealed');
    assert.equal(hub.lesson?.items.get(itemId)?.verdicts?.get(joined.body.studentRef), true);
    await practice.getByRole('button', { name: '返回统计', exact: true }).click();
    await practice.getByText('100%', { exact: true }).first().waitFor();
    await practice.screenshot({ path: join(output, '02-cloud-statistics.png') });
    const mockScreen = (instance: ElectronApplication, sample: string) =>
      instance.evaluate(({ desktopCapturer, systemPreferences, nativeImage, screen }, path) => {
        if (process.platform === 'darwin') systemPreferences.getMediaAccessStatus = () => 'granted';
        const image = nativeImage.createFromPath(path).resize({ width: 1600, quality: 'best' });
        desktopCapturer.getSources = () =>
          Promise.resolve(
            screen.getAllDisplays().map((display) => ({
              display_id: String(display.id),
              id: `screen:${display.id}:0`,
              name: 'Synthetic screen',
              thumbnail: image,
              appIcon: nativeImage.createEmpty(),
            })),
          );
      }, sample);
    await mockScreen(app, join(output, '02-cloud-statistics.png'));
    const toolbar = await pageFor(app, '#toolbar');
    await toolbar.getByRole('button', { name: '投到平板', exact: true }).click();
    const firstScene = await student.next('scene.changed');
    assert.equal(firstScene.body.kind, 'image');
    assert.equal((await otherStudent.next('scene.changed')).body.sceneId, firstScene.body.sceneId);
    const screenUrl = firstScene.body.image!.url;
    assert.equal((await download({}, screenUrl)).status, 401);
    const screenFrame = await download({ authorization: `Bearer ${joined.body.httpToken}` }, screenUrl);
    assert.equal(screenFrame.status, 200);
    assert.equal(screenFrame.cache, 'no-store');
    assert.deepEqual([...screenFrame.bytes.subarray(0, 3)], [0xff, 0xd8, 0xff]);
    await writeFile(join(output, '05-projected-frame.jpg'), screenFrame.bytes);
    assert.equal(await hub.files.getAsync(screenUrl), undefined);
    await toolbar.getByRole('button', { name: '停止投屏', exact: true }).waitFor();
    await toolbar.screenshot({ path: join(output, '04-cloud-projection.png') });
    await sleep(2300);
    assert.equal(student.frames.filter((frame) => frame.type === 'scene.changed').length, 1);
    await mockScreen(app, join(output, '01-cloud-classroom.png'));
    for (let i = 0; i < 100 && hub.lesson?.scene?.image?.url === screenUrl; i++) await sleep(50);
    const nextScreenUrl = hub.lesson?.scene?.image?.url;
    assert(nextScreenUrl && nextScreenUrl !== screenUrl);
    const studentAuth = { authorization: `Bearer ${joined.body.httpToken}` };
    assert.equal((await download(studentAuth, screenUrl)).status, 404);
    assert.equal((await download(studentAuth, nextScreenUrl)).status, 200);
    await toolbar.getByRole('button', { name: '停止投屏', exact: true }).click();
    await waitView(classroom, (view) => view.lesson?.projecting === false);
    assert.equal((await download(studentAuth, nextScreenUrl)).status, 404);
    assert(
      (await readFile(join(cloudOptions.root, 'lessons', lessonId, 'events.jsonl'), 'utf8')).includes(submissionId),
    );
    assert(!(await readFile(join(cloudOptions.root, 'lessons', lessonId, 'events.jsonl'), 'utf8')).includes(screenUrl));
    const firstProfile = await readdir(join(root, 'teacher-a', 'board'));
    assert(!firstProfile.includes('lessons'));
    assert(!firstProfile.includes('prepared.bin'));

    await app.close();
    app = undefined;
    student.ws.terminate();
    otherStudent.ws.terminate();
    await hub.close();
    hub = await startCloudClassroom(cloudOptions);
    app = await launch('teacher-b');
    classroom = await pageFor(app);
    const restored = await waitView(classroom, (view) => view.lesson?.items[0]?.status === 'revealed');
    assert.equal(restored.lesson?.lessonId, lessonId);
    assert.equal(restored.lesson?.items[0]?.exerciseTitle, name);
    assert.equal(restored.preparation?.folders.find((folder) => folder.name === name)?.count, 1);
    assert.equal(restored.prepared?.drafts[0]?.figureUrls[0], figure);
    assert.equal(
      await classroom.evaluate((url) => window.board.imagePreview(url), figure),
      `data:image/png;base64,${png.toString('base64')}`,
    );
    assert(!(await readdir(join(root, 'teacher-b', 'board'))).includes('lessons'));
    assert.deepEqual(errors, []);
    console.log(
      'Cloud classroom UI passed: WSS join, figure, private student work, submission, grading, statistics, ephemeral screen projection, restart',
    );
  } finally {
    student?.ws.terminate();
    otherStudent?.ws.terminate();
    if (app) await app.close();
    if (hub) await hub.close();
    await new Promise<void>((done) => proxy.close(() => done()));
    await rm(root, { recursive: true, force: true });
  }
}

void main().catch((error: unknown) => {
  console.error(error);
  process.exitCode = 1;
});
