import { describe, expect, it } from 'vitest';
import { DEFAULT_TOOLS, mergeToolOrder, parseToolOrder } from '../src/renderer/src/toolbar/tools';

describe('工具条布局偏好', () => {
  it('保留完整的自定义排列', () => {
    expect(parseToolOrder(['timer', 'canvas', 'quiz', 'classroom']).map((tool) => tool.id)).toEqual([
      'timer',
      'canvas',
      'quiz',
      'classroom',
      'interactive',
      'task',
      'screen',
      'courseware',
      'more',
      'fold',
    ]);
  });
  it('所有按钮可跨原分区排序并忽略已废弃的 practice/prepared', () => {
    const ids = [
      'more',
      'task',
      'fold',
      'timer',
      'classroom',
      'courseware',
      'canvas',
      'practice',
      'quiz',
      'interactive',
      'screen',
      'prepared',
    ];
    expect(parseToolOrder(ids).map((tool) => tool.id)).toEqual(
      ids.filter((id) => id !== 'prepared' && id !== 'practice'),
    );
  });
  it('重排可见按钮后，隐藏任务的位置和完整排序保留', () => {
    const visible = DEFAULT_TOOLS.filter((tool) => tool.id !== 'task').reverse();
    const merged = mergeToolOrder(DEFAULT_TOOLS, visible);
    expect(merged.filter((tool) => tool.id !== 'task')).toEqual(visible);
    expect(merged.findIndex((tool) => tool.id === 'task')).toBe(DEFAULT_TOOLS.findIndex((tool) => tool.id === 'task'));
    expect(parseToolOrder(merged.map((tool) => tool.id))).toEqual(merged);
  });
  it('损坏、重复、缺失和未知工具均恢复完整默认布局', () => {
    for (const value of [
      null,
      {},
      ['canvas'],
      ['canvas', 'canvas', 'timer', 'practice'],
      ['unknown', 'canvas', 'practice', 'timer'],
    ])
      expect(parseToolOrder(value)).toEqual(DEFAULT_TOOLS);
  });
});
