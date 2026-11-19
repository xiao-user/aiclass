import { describe, expect, it } from 'vitest';
import type { BoardView } from '../src/shared/board-view';
import { toolbarTask } from '../src/renderer/src/toolbar/task';
const view = (patch: Record<string, unknown> = {}): BoardView =>
  ({
    lesson: { ended: false, buzz: null, items: [], counts: { joined: 6, online: 5, roster: 8 }, ...patch },
  }) as unknown as BoardView;
describe('控制条当前任务', () => {
  it('未上课只进入课堂设置，不自动开课', () => {
    expect(toolbarTask({ lesson: null } as BoardView)).toMatchObject({
      label: '上课',
      target: 'classroom',
      collect: false,
    });
    expect(toolbarTask(view({ ended: true }))).toMatchObject({ label: '上课', collect: false });
    expect(toolbarTask(view())).toBeNull();
  });
  it('多题提交进度按份数汇总，不把单题人数作为分母', () => {
    expect(
      toolbarTask(
        view({
          items: [
            { status: 'open', submitted: 4 },
            { status: 'open', submitted: 2 },
            { status: 'revealed', submitted: 6 },
          ],
        }),
      ),
    ).toMatchObject({ label: '收卷', detail: '已交 6/12', collect: true, target: 'practice' });
  });
  it('收卷后只唤回结果，不能隐式揭晓；已揭晓后允许准备下一轮', () => {
    expect(toolbarTask(view({ items: [{ status: 'closed' }] }))).toMatchObject({
      label: '查看结果',
      target: 'practice',
      collect: false,
    });
    expect(toolbarTask(view({ items: [{ status: 'revealed' }] }))).toBeNull();
  });
  it('抢答进行中唤回现有轮次，旧抢答结果不阻塞出题', () => {
    expect(toolbarTask(view({ buzz: { phase: 'open' } }))).toMatchObject({ label: '查看抢答', target: 'classroom' });
    expect(toolbarTask(view({ buzz: { phase: 'closed' } }))).toBeNull();
  });
});
