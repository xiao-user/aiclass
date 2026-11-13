// 本地判分和网关 judge.py 对齐：契约样例里的判分用例是 2026-11-11 用网关实际跑出来的。
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { judgeAnswer, judgeText } from '../../src/main/hub/core/judge';
import { evaluateNumber, numericAttempt, parseStudentNumber } from '../../src/main/hub/core/math';

interface JudgeCase {
  readonly kind: 'choice' | 'number' | 'expression';
  readonly key: string;
  readonly answer: string;
  readonly correct: boolean;
  readonly localJudge: 'required' | 'online_only';
}

const samples = JSON.parse(
  readFileSync(
    fileURLToPath(new URL('../../../../packages/classroom-protocol/contract/contract-samples.json', import.meta.url)),
    'utf8',
  ),
) as { judgeCases: JudgeCase[] };

describe('和网关 judge.py 对齐', () => {
  for (const c of samples.judgeCases) {
    it(`${c.kind}：答案 ${c.key}，学生写 ${JSON.stringify(c.answer)} → ${c.correct}`, () => {
      const result = judgeText(c.kind, c.key, c.answer);
      if (c.localJudge === 'required') expect(result).toBe(c.correct);
      else expect(result === 'online' || result === c.correct).toBe(true);
    });
  }

  it('要本地判的用例一条都没漏', () => {
    expect(samples.judgeCases.filter((c) => c.localJudge === 'required').length).toBeGreaterThanOrEqual(18);
  });
});

describe('数值解析', () => {
  it.each([
    ['1/2', 0.5],
    ['50%', 0.5],
    ['２.５×１０^４', 25000],
    ['4√6', 4 * Math.sqrt(6)],
    ['2π', 2 * Math.PI],
    ['-(3+1)^2', -16],
    ['2(3+1)', 8],
    ['x=5', 5],
    ['12米', 12],
    ['3+2=5', 5],
  ])('%s → %d', (raw, value) => {
    expect(parseStudentNumber(raw)).toBeCloseTo(value, 9);
  });

  it('等式链前后矛盾：读得懂但算错了', () => {
    expect(numericAttempt('3+2=6')).toEqual({ recognized: true, value: undefined });
  });

  it.each(['x+1', 'abc', '', '1/0', '2^999', 'sqrt', '10, 12', '1e5'])('%s 不是数值', (raw) => {
    expect(parseStudentNumber(raw)).toBeUndefined();
  });

  it('LaTeX 答案键', () => {
    expect(evaluateNumber('4\\sqrt{6}')).toBeCloseTo(4 * Math.sqrt(6), 9);
    expect(evaluateNumber('\\frac{3}{4}+1')).toBeCloseTo(1.75, 9);
    expect(evaluateNumber('$2\\times 10^{3}$')).toBe(2000);
  });
});

describe('按协议的答案键判', () => {
  it('单选、多选、判断', () => {
    const label = { answerLabel: '', keyStatus: 'verified' } as const;
    expect(judgeAnswer({ kind: 'choice', option: 'b', ...label }, { kind: 'choice', option: 'b' })).toBe(true);
    expect(judgeAnswer({ kind: 'choice', option: 'b', ...label }, { kind: 'choice', option: 'c' })).toBe(false);
    expect(
      judgeAnswer(
        { kind: 'multi_choice', options: ['a', 'c'], ...label },
        { kind: 'multi_choice', options: ['c', 'a'] },
      ),
    ).toBe(true);
    expect(
      judgeAnswer({ kind: 'multi_choice', options: ['a', 'c'], ...label }, { kind: 'multi_choice', options: ['a'] }),
    ).toBe(false);
    expect(judgeAnswer({ kind: 'true_false', value: false, ...label }, { kind: 'true_false', value: false })).toBe(
      true,
    );
  });

  it('没交、不判分的题、主观题都是 null；作答形状和题不符算错', () => {
    const label = { answerLabel: '', keyStatus: 'verified' } as const;
    expect(judgeAnswer({ kind: 'choice', option: 'b', ...label }, undefined)).toBeNull();
    expect(judgeAnswer({ kind: 'none', ...label }, { kind: 'photo', url: `/files/${'a'.repeat(64)}.jpg` })).toBeNull();
    expect(judgeAnswer({ kind: 'choice', option: 'b', ...label }, { kind: 'number', text: '2' })).toBe(false);
  });

  it('式子题本地判不了就要联网', () => {
    const key = { kind: 'expression', text: 'x^2-1', answerLabel: '', keyStatus: 'verified' } as const;
    expect(judgeAnswer(key, { kind: 'expression', text: '(x+1)(x-1)' })).toBe('online');
    expect(judgeAnswer(key, { kind: 'expression', text: 'x^2 - 1' })).toBe(true);
  });
});
