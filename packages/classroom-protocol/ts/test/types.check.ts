// 只给 tsc 看的类型检查：生成的类型能表达样例里的帧，也能挡住形状不对的作答。
import type { Answer, AnswerKey, AnswerSubmitFrame, HubFrame, ItemOpenedFrame } from '../src/index.ts';

export const submit = {
  v: 1,
  type: 'answer.submit',
  id: '01JD3Q7Z000000000000000002',
  lessonId: 'les_7Kq2Lm9Pz4Xw',
  seq: 3,
  ack: 2,
  sentAt: '2026-11-11T09:12:22.000Z',
  body: {
    itemId: 'itm_q001',
    submissionId: '3f2b6c1e-8d4a-4e2b-9c1d-5a6b7c8d9e0f',
    answer: { kind: 'choice', option: 'b' },
    elapsedMs: 21500,
    createdOffline: false,
  },
} satisfies AnswerSubmitFrame;

export const keys: readonly AnswerKey[] = [
  { kind: 'choice', option: 'b', answerLabel: 'B. $4$', keyStatus: 'corroborated' },
  { kind: 'number', text: '0.5', answerLabel: '0.5', keyStatus: 'verified' },
  { kind: 'none', answerLabel: '', keyStatus: 'unconfirmed' },
];

// @ts-expect-error 单选的作答带的是 option，不是 options
export const wrongShape: Answer = { kind: 'choice', options: ['a'] };

// @ts-expect-error 发给学生的题目没有答案字段
export const leaked: ItemOpenedFrame['body']['item'] = { answer: 'b' };

/** 按 type 收窄后，事件帧才有 rev。 */
export function revOf(frame: HubFrame): number | undefined {
  switch (frame.type) {
    case 'item.opened':
    case 'item.revealed':
      return frame.rev;
    case 'answer.ack':
      // @ts-expect-error 直接回复不带 rev
      return frame.rev;
    default:
      return undefined;
  }
}
