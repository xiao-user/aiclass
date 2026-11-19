import { describe, expect, it } from 'vitest';
import { CanvasInbox } from '../src/main/board/canvas-inbox';
import { parseCanvasImage } from '../src/shared/canvas-inbox';
const image = { svg: '<svg></svg>', width: 100, height: 80 };
describe('跨窗口画布投递', () => {
  it('未确认的内容重复读取仍在，确认后移除且重试确认安全', () => {
    const inbox = new CanvasInbox();
    inbox.sync('lesson-a');
    expect(inbox.send('lesson-a', image)).toBe(true);
    const messages = inbox.read('lesson-a');
    expect(messages).toHaveLength(1);
    expect(inbox.read('lesson-a')).toEqual(messages);
    inbox.ack(
      'lesson-b',
      messages.map((item) => item.id),
    );
    expect(inbox.read('lesson-a')).toEqual(messages);
    inbox.ack(
      'lesson-a',
      messages.map((item) => item.id),
    );
    inbox.ack(
      'lesson-a',
      messages.map((item) => item.id),
    );
    expect(inbox.read('lesson-a')).toEqual([]);
  });
  it('切课清理待投内容，旧窗口的迟到投递不能进入新课', () => {
    const inbox = new CanvasInbox();
    inbox.sync('lesson-a');
    inbox.send('lesson-a', image);
    inbox.sync('lesson-b');
    expect(inbox.read('lesson-a')).toEqual([]);
    expect(inbox.send('lesson-a', image)).toBe(false);
    expect(inbox.read('lesson-b')).toEqual([]);
    expect(inbox.send('lesson-b', image)).toBe(true);
  });
  it('队列有界，避免隐藏窗口无限积累图片', () => {
    const inbox = new CanvasInbox();
    for (let i = 0; i < 16; i++) expect(inbox.send('scratch', image)).toBe(true);
    expect(inbox.send('scratch', image)).toBe(false);
  });
  it('拒绝超大图片、非有限尺寸和不完整输入', () => {
    expect(parseCanvasImage(image)).toEqual(image);
    for (const patch of [
      { width: NaN },
      { height: Infinity },
      { width: 0 },
      { height: 8001 },
      { svg: 'x'.repeat(500001) },
    ])
      expect(parseCanvasImage({ ...image, ...patch })).toBeUndefined();
    expect(parseCanvasImage(null)).toBeUndefined();
  });
});
