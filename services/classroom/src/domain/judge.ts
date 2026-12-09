import type { AnswerKey, StudentAnswer } from '../domain/types.js';

function normalizeText(value: string): string {
  return value.trim().replace(/\s+/g, '').toLowerCase();
}

export function judgeObjective(key: AnswerKey, answer: StudentAnswer): boolean | null {
  if (key.kind === 'none') return null;
  if (key.kind === 'choice' && answer.kind === 'choice') {
    if (!key.option || !answer.option) return null;
    return key.option.trim().toLowerCase() === answer.option.trim().toLowerCase();
  }
  if (key.kind === 'multi_choice' && answer.kind === 'multi_choice') {
    const expected = [...new Set((key.options ?? []).map((o) => o.trim().toLowerCase()))].sort();
    const actual = [...new Set((answer.options ?? []).map((o) => o.trim().toLowerCase()))].sort();
    if (expected.length === 0) return null;
    return expected.length === actual.length && expected.every((v, i) => v === actual[i]);
  }
  if (key.kind === 'true_false' && answer.kind === 'true_false') {
    if (typeof key.value !== 'boolean' || typeof answer.value !== 'boolean') return null;
    return key.value === answer.value;
  }
  if ((key.kind === 'number' || key.kind === 'expression') && (answer.kind === 'number' || answer.kind === 'expression')) {
    if (!key.text || !answer.text) return null;
    const expectedNum = Number(key.text.trim());
    const actualNum = Number(answer.text.trim());
    if (Number.isFinite(expectedNum) && Number.isFinite(actualNum)) {
      return Math.abs(expectedNum - actualNum) < 1e-6;
    }
    return normalizeText(key.text) === normalizeText(answer.text);
  }
  return null;
}

export function answerDisplayLabel(answer: StudentAnswer): string {
  switch (answer.kind) {
    case 'choice':
      return (answer.option ?? '').toUpperCase();
    case 'multi_choice':
      return [...new Set((answer.options ?? []).map((o) => o.toUpperCase()))].sort().join('+');
    case 'true_false':
      return answer.value ? '对' : '错';
    case 'number':
    case 'expression':
      return (answer.text ?? '').trim();
    case 'ink':
      return '手写';
    case 'photo':
      return '拍照';
  }
}
