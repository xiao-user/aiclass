import { describe, expect, it } from 'vitest';
import type { BoardView, BuzzView } from '../src/shared/board-view';
import { stageOf } from '../src/renderer/src/app/stage';

const dismissed = new Set<string>();
const view = (phase: BuzzView['phase']) =>
  ({ lesson: { ended: false, items: [], buzz: { buzzId: 'buzz-1', phase } } }) as unknown as BoardView;

describe('课堂阶段判定', () => {
  it('未关闭的抢答展示抢答舞台，忽略后返回课堂概览', () => {
    expect(stageOf(view('closed'), dismissed).kind).toBe('buzz');
    expect(stageOf(view('closed'), new Set(['buzz-1'])).kind).toBe('join');
  });
  it('进行中的抢答保持抢答舞台', () => {
    for (const phase of ['arming', 'open'] as const) expect(stageOf(view(phase), dismissed).kind).toBe('buzz');
  });
});
