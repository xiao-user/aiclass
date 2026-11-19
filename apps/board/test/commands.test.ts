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
  it('原生答案窗测量与取消必须携带有效代次和有限尺寸', () => {
    expect(parseCommand({ c: 'capture.editor.size', at: 1, width: 480, height: 640 })).toBeDefined();
    for (const height of [0, -1, Number.NaN, Number.POSITIVE_INFINITY, 100001])
      expect(parseCommand({ c: 'capture.editor.size', at: 1, width: 480, height })).toBeUndefined();
    expect(parseCommand({ c: 'capture.editor.close', at: 1 })).toBeDefined();
    expect(parseCommand({ c: 'capture.editor.close', at: 0 })).toBeUndefined();
  });
  it('截图就绪只接受有效会话时间标记', () => {
    expect(parseCommand({ c: 'capture.ready', at: 123 })).toEqual({ c: 'capture.ready', at: 123 });
    for (const at of [undefined, '123', 0, -1, 1.5, Number.NaN, Number.POSITIVE_INFINITY])
      expect(parseCommand({ c: 'capture.ready', at })).toBeUndefined();
  });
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

  it('发题：1～100 道、每道形状对、倒计时在 1 小时以内', () => {
    expect(parseCommand({ c: 'items.open', drafts: [draft], allowChange: true, timerSeconds: 60 })).toBeDefined();
    expect(parseCommand({ c: 'items.open', drafts: [], allowChange: true, timerSeconds: null })).toBeUndefined();
    expect(
      parseCommand({ c: 'items.open', drafts: Array(101).fill(draft), allowChange: true, timerSeconds: null }),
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

  it('窗口模式、屏幕 ID 和退出命令经过白名单校验', () => {
    for (const mode of ['full', 'windowed', 'toolbar']) expect(parseCommand({ c: 'window.mode', mode })).toBeDefined();
    expect(parseCommand({ c: 'window.mode', mode: 'shell' })).toBeUndefined();
    for (const displayId of [Infinity, NaN, 1.5, '2'])
      expect(parseCommand({ c: 'window.move', displayId })).toBeUndefined();
    expect(parseCommand({ c: 'window.move', displayId: 2 })).toEqual({ c: 'window.move', displayId: 2 });
    expect(parseCommand({ c: 'app.quit' })).toEqual({ c: 'app.quit' });
  });

  it('工具窗口入口、停靠和面板命令只认枚举及布尔参数', () => {
    for (const kind of ['classroom', 'canvas', 'practice', 'timer', 'toolbar'])
      expect(parseCommand({ c: 'window.open', kind })).toBeDefined();
    for (const kind of ['http://example.com', 'shell', undefined])
      expect(parseCommand({ c: 'window.open', kind })).toBeUndefined();
    expect(parseCommand({ c: 'window.panel', open: 'true' })).toBeUndefined();
    expect(parseCommand({ c: 'window.panel', open: true })).toBeDefined();
    expect(parseCommand({ c: 'window.panel', open: true, panel: 'quit' })).toBeDefined();
    expect(parseCommand({ c: 'window.panel', open: true, panel: 'shell' })).toBeUndefined();
    expect(parseCommand({ c: 'window.panel.size', panel: 'more', width: 480, height: 300 })).toBeDefined();
    for (const height of [0, -1, 0.5, Infinity, NaN, '300'])
      expect(parseCommand({ c: 'window.panel.size', panel: 'more', width: 480, height })).toBeUndefined();
    expect(parseCommand({ c: 'window.panel.size', panel: 'shell', width: 480, height: 300 })).toBeUndefined();
    expect(parseCommand({ c: 'window.toolbar', folded: 'true' })).toBeUndefined();
    expect(parseCommand({ c: 'window.toolbar', folded: true })).toBeDefined();
    expect(parseCommand({ c: 'window.anchor', anchor: 'center' })).toBeDefined();
    expect(parseCommand({ c: 'window.anchor', anchor: 'bottom' })).toBeUndefined();
    expect(parseCommand({ c: 'window.place', side: 'left' })).toBeDefined();
    expect(parseCommand({ c: 'window.place', side: 'top' })).toBeUndefined();
    for (const c of ['window.hide', 'window.return', 'window.arrange']) expect(parseCommand({ c })).toEqual({ c });
  });

  it('工具切换只允许内容窗口，不允许隐藏控制条或操作辅助弹窗', () => {
    for (const kind of ['classroom', 'canvas', 'practice', 'timer'])
      expect(parseCommand({ c: 'window.toggle', kind })).toEqual({ c: 'window.toggle', kind });
    for (const kind of ['toolbar', 'toolbar-panel', 'shell', undefined])
      expect(parseCommand({ c: 'window.toggle', kind })).toBeUndefined();
  });

  it('字符串有长度上限', () => {
    expect(parseCommand({ c: 'lesson.start', title: '一次函数' })).toBeDefined();
    expect(parseCommand({ c: 'lesson.start', title: 'x'.repeat(41) })).toBeUndefined();
    expect(parseCommand({ c: 'focus.set', mode: 'free', message: 'y'.repeat(41) })).toBeUndefined();
    expect(parseCommand({ c: 'focus.set', mode: 'kiosk', message: null })).toBeUndefined();
  });
});

it('更多按钮位置只接受零到一的有限比例', () => {
  for (const anchor of [-1, 2, Number.NaN, Number.POSITIVE_INFINITY, '0.5'])
    expect(parseCommand({ c: 'window.panel', open: true, anchor })).toBeUndefined();
  expect(parseCommand({ c: 'window.panel', open: true, anchor: 0.25 })).toBeDefined();
});
