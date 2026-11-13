// 界面发来的命令先过 parseCommand（渲染进程的数据当不可信，安全清单第 17 条）：形状不对的一律不认。
import { describe, expect, it } from 'vitest';
import { parseCommand, type ItemDraftInput } from '../src/shared/commands';

const draft: ItemDraftInput = {
  kind: 'choice',
  source: 'teacher',
  problemId: 'live-1',
  problemType: 'choice',
  stem: '选一个',
  options: [
    { key: 'a', text: '' },
    { key: 'b', text: '' },
  ],
  figureUrls: [],
  kp: [],
  difficulty: 2,
  aiGenerated: false,
  key: { kind: 'choice', option: 'b', answerLabel: 'B', keyStatus: 'teacher_confirmed' },
};

describe('parseCommand', () => {
  it('不带参数的命令照收', () => {
    for (const c of ['lesson.end', 'items.close', 'scene.clear', 'join.copyLink', 'buzz.cancel'] as const) {
      expect(parseCommand({ c })).toEqual({ c });
    }
  });

  it('不认识的命令、不是对象的输入：不认', () => {
    expect(parseCommand({ c: 'shell.exec', cmd: 'rm -rf /' })).toBeUndefined();
    expect(parseCommand('lesson.end')).toBeUndefined();
    expect(parseCommand(null)).toBeUndefined();
    expect(parseCommand(['lesson.end'])).toBeUndefined();
  });

  it('发题：1～8 道、每道形状对、倒计时在 1 小时以内', () => {
    expect(parseCommand({ c: 'items.open', drafts: [draft], allowChange: true, timerSeconds: 60 })).toBeDefined();
    expect(parseCommand({ c: 'items.open', drafts: [], allowChange: true, timerSeconds: null })).toBeUndefined();
    expect(
      parseCommand({ c: 'items.open', drafts: Array(9).fill(draft), allowChange: true, timerSeconds: null }),
    ).toBeUndefined();
    expect(parseCommand({ c: 'items.open', drafts: [draft], allowChange: true, timerSeconds: 7200 })).toBeUndefined();
    expect(
      parseCommand({ c: 'items.open', drafts: [{ ...draft, kind: 'essay' }], allowChange: true, timerSeconds: null }),
    ).toBeUndefined();
    expect(
      parseCommand({
        c: 'items.open',
        drafts: [{ ...draft, options: [{ key: 'ab', text: '' }] }],
        allowChange: true,
        timerSeconds: null,
      }),
    ).toBeUndefined();
  });

  it('字符串有长度上限', () => {
    expect(parseCommand({ c: 'lesson.start', title: '一次函数' })).toBeDefined();
    expect(parseCommand({ c: 'lesson.start', title: 'x'.repeat(41) })).toBeUndefined();
    expect(parseCommand({ c: 'focus.set', mode: 'free', message: 'y'.repeat(41) })).toBeUndefined();
    expect(parseCommand({ c: 'focus.set', mode: 'kiosk', message: null })).toBeUndefined();
  });
});
