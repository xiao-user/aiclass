import { randomBytes } from 'node:crypto';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { startCloudClassroom } from '../src/main/hub/cloud';
import type { HubService } from '../src/main/hub/service';

const roots: string[] = [];
const hubs: HubService[] = [];

afterEach(async () => {
  for (const hub of hubs.splice(0)) await hub.close();
  for (const dir of roots.splice(0)) rmSync(dir, { recursive: true, force: true });
});

describe('cloud classroom SSE push', () => {
  it('streams immediate change events to authenticated teachers and rejects unauthenticated requests', async () => {
    const root = mkdtempSync(join(tmpdir(), 'cloud-sse-'));
    roots.push(root);
    const token = 't'.repeat(40);
    const hub = await startCloudClassroom({
      root,
      origin: 'https://classroom.example.test',
      teacherToken: token,
      storageKey: randomBytes(32),
      port: 0,
      host: '127.0.0.1',
    });
    hubs.push(hub);

    const baseUrl = `http://127.0.0.1:${hub.port}/classroom/v1/teacher`;
    const unauth = await fetch(`${baseUrl}?events`);
    expect(unauth.status).toBe(401);

    const abort = new AbortController();
    const sse = await fetch(`${baseUrl}?events`, {
      headers: { authorization: `Bearer ${token}`, accept: 'text/event-stream' },
      signal: abort.signal,
    });
    expect(sse.status).toBe(200);
    expect(sse.headers.get('content-type')).toContain('text/event-stream');

    const reader = sse.body!.getReader() as ReadableStreamDefaultReader<Uint8Array>;
    const decoder = new TextDecoder();
    const first = await reader.read();
    expect(decoder.decode(first.value)).toContain('data: {"seq":0}');

    const created = await fetch(baseUrl, {
      method: 'POST',
      headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      body: JSON.stringify({ c: 'prepared.create', name: '互动测试', module: 'interactive', subject: '数学' }),
    });
    expect(created.status).toBe(200);

    const pushed = await reader.read();
    expect(decoder.decode(pushed.value)).toContain('data: {"seq":1}');

    abort.abort();
    await reader.cancel().catch(() => {});
  });
});
