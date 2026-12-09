import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { expect, it, vi } from 'vitest';
import { ExerciseArchiveSync, type ExerciseArchive } from '../../src/main/gateway/exercise-archive';
import { EventLog } from '../../src/main/hub/store/event-log';
import { FileStore } from '../../src/main/hub/store/file-store';
import { plainSecretBox } from '../../scripts/plain-secret-box';
import { choiceItem, Driver } from './driver';

it('retries a completed offline lesson from disk, including its original figure and accepted answer', async () => {
  const root = await mkdtemp(join(tmpdir(), 'aiclass-archive-'));
  const driver = new Driver();
  const files = new FileStore(root);
  const bytes = Buffer.from('89504e470d0a1a0a', 'hex');
  const figure = files.put(bytes, 'png');
  const item = choiceItem('itm_q001');
  const ref = driver.join('1');
  driver.run(
    driver.lesson.openItems(
      [
        {
          ...item,
          item: {
            ...item.item,
            problem: { ...item.item.problem, figures: [{ id: 'figure-1', url: figure, caption: '图' }] },
          },
        },
      ],
      { allowChange: true },
      driver.now,
    ),
  );
  const answer = driver.lesson.submit(
    ref,
    {
      itemId: item.item.itemId,
      answer: { kind: 'choice', option: 'b' },
      submissionId: '3f2b6c1e-8d4a-4e2b-9c1d-000000000001',
      elapsedMs: 1200,
      createdOffline: true,
    },
    1,
    driver.now,
  );
  for (const event of answer.events) driver.commit(event);
  driver.run(driver.lesson.closeItems(undefined, driver.tick(100).now));
  driver.run(driver.lesson.reveal(item.item.itemId, {}, driver.now));
  driver.run(driver.lesson.end(driver.now));
  const log = EventLog.create(root, driver.lesson.lessonId);
  log.append(driver.events);
  log.close();
  const offline = new ExerciseArchiveSync(root, plainSecretBox, files, () => undefined);
  offline.observe(driver.lesson, {
    className: '演示',
    students: [{ seat: '1', name: '甲', deviceId: 'private-device' }],
  });
  await offline.close();

  const settings = { url: 'http://localhost:8787', token: 'board-token' };
  const uploads: ExerciseArchive[] = [];
  const images: Uint8Array[] = [];
  vi.stubGlobal('fetch', (url: string, init: RequestInit) => {
    expect(new Headers(init.headers).get('authorization')).toBe('Bearer board-token');
    if (url.includes('/archive-figures/')) images.push(init.body as Uint8Array);
    else uploads.push(JSON.parse(init.body as string) as ExerciseArchive);
    return Promise.resolve(new Response(null, { status: 204 }));
  });
  const resumed = new ExerciseArchiveSync(root, plainSecretBox, files, () => settings);
  try {
    await vi.waitFor(() => expect(uploads).toHaveLength(1));
    expect(images).toEqual([new Uint8Array(bytes)]);
    expect(uploads[0]).toMatchObject({
      endedAt: driver.now,
      exercises: [{ submitted: 1, right: 1 }],
      items: [{ figureUrls: [figure] }],
    });
    expect(uploads[0]?.events).toContainEqual({
      ...answer.events[0],
      t: 'answer.accepted',
      answer: { kind: 'choice', option: 'b' },
    });
    expect(JSON.stringify(uploads[0])).not.toMatch(/joinToken|installId|private-device/);
  } finally {
    await resumed.close();
    vi.unstubAllGlobals();
    await rm(root, { recursive: true, force: true });
  }
});
