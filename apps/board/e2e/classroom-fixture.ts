import { randomUUID } from 'node:crypto';
import { setTimeout as sleep } from 'node:timers/promises';
import type { ClientFrame, HubFrame } from '@aiclass/classroom-protocol';
import type { Page } from 'playwright-core';
import type WebSocket from 'ws';
import type { BoardView } from '../src/shared/board-view';

export async function waitView(page: Page, predicate: (view: BoardView) => boolean) {
  for (let i = 0; i < 200; i++) {
    const view = await page.evaluate(() => window.board.getView());
    if (predicate(view)) return view;
    await sleep(50);
  }
  throw new Error('Classroom state not reached');
}
export class Student {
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
