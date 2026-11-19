import { describe, expect, it } from 'vitest';
import type { BoardView, BuzzView } from '../src/shared/board-view';
import { stageOf } from '../src/renderer/src/app/stage';
const dismissed = { items: new Set<string>(), buzzes: new Set<string>() };
const view = (phase: BuzzView['phase']) =>
  ({ lesson: { ended: false, items: [], buzz: { buzzId: 'buzz-1', phase } } }) as unknown as BoardView;
describe('独立答题窗口的流程', () => {
  it('课堂窗口保留未看完的抢答结果，答题窗口不被旧结果阻塞', () => {
    expect(stageOf(view('closed'), dismissed, 'classroom').kind).toBe('buzz');
    expect(stageOf(view('closed'), dismissed, 'practice').kind).toBe('join');
  });
  it('进行中的抢答仍阻止新发题，保持单一课堂的业务规则', () => {
    for (const phase of ['arming', 'open'] as const)
      expect(stageOf(view(phase), dismissed, 'practice').kind).toBe('buzz');
  });
});
