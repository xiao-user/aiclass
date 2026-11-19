import { describe, expect, it } from 'vitest';
import { planRosterAddition } from '../src/shared/roster-input';

describe('adding students', () => {
  it('accepts a single name and a pasted column with a header', () => {
    expect(planRosterAddition('张三', [])).toEqual({ students: [{ seat: '1', name: '张三' }] });
    expect(planRosterAddition('\n姓名\r\n张三\r\n李四\n', [])).toEqual({
      students: [
        { seat: '1', name: '张三' },
        { seat: '2', name: '李四' },
      ],
    });
  });

  it('reserves explicit seats first and preserves existing students when a full table is pasted again', () => {
    expect(planRosterAddition('座号\t姓名\n001\t张三\n王五\n2\t李四', [{ seat: '1', name: '张三' }])).toEqual({
      students: [
        { seat: '3', name: '王五' },
        { seat: '2', name: '李四' },
      ],
    });
  });

  it('returns no partial additions when a later row would overwrite an existing seat', () => {
    expect(planRosterAddition('王五\n01 李四', [{ seat: '1', name: '张三' }])).toEqual({
      error: '第 2 行的 1 号座位已被使用。可删掉座号自动分配。',
    });
  });

  it('allows homonyms and reports a full roster without assigning a seat outside the valid range', () => {
    expect(planRosterAddition('张三', [{ seat: '1', name: '张三' }])).toEqual({
      students: [{ seat: '2', name: '张三' }],
    });
    const full = Array.from({ length: 999 }, (_, index) => ({ seat: String(index + 1), name: '学生' }));
    expect(planRosterAddition('张三', full)).toEqual({ error: '没有可分配的座号。' });
  });
});
