import type { Answer, AnswerKey } from '@aiclass/classroom-protocol';
import { evaluateNumber, normalizeAnswer, parseStudentNumber } from './math';

export type Verdict = boolean | null;
export type LocalVerdict = Verdict | 'online';

const DEGREE_TAIL = /\s*(?:\^\s*\{?\s*\\circ\s*\}?|\\degree|°|度)\s*$/;
const TOLERANCE = 1e-6;

export function judgeText(kind: 'choice' | 'number' | 'expression', key: string, answer: string): boolean | 'online' {
  let text = answer.trim();
  if (text === '') return false;
  if (kind === 'choice') return text.toLowerCase() === key.trim().toLowerCase();
  text = text.replace(DEGREE_TAIL, '');
  if (kind === 'number') {
    const expected = evaluateNumber(key);
    const given = parseStudentNumber(text);
    if (expected !== undefined && given !== undefined) {
      return Math.abs(given - expected) <= TOLERANCE * Math.max(1, Math.abs(expected));
    }
  }
  return normalizeAnswer(text) === normalizeAnswer(key) ? true : 'online';
}

function sameSet(a: readonly string[], b: readonly string[]): boolean {
  const left = new Set(a.map((value) => value.toLowerCase()));
  const right = new Set(b.map((value) => value.toLowerCase()));
  return left.size === right.size && [...left].every((value) => right.has(value));
}

export function judgeAnswer(key: AnswerKey, answer: Answer | undefined): LocalVerdict {
  if (answer === undefined || key.kind === 'none') return null;
  switch (key.kind) {
    case 'choice':
      return answer.kind === 'choice' && answer.option.toLowerCase() === key.option.toLowerCase();
    case 'multi_choice':
      return answer.kind === 'multi_choice' && sameSet(answer.options, key.options);
    case 'true_false':
      return answer.kind === 'true_false' && answer.value === key.value;
    case 'number':
      if (answer.kind !== 'number')
        return answer.kind === 'expression' ? judgeText('expression', key.text, answer.text) : false;
      return judgeText('number', key.text, answer.text);
    case 'expression':
      if (answer.kind !== 'expression' && answer.kind !== 'number') return false;
      return judgeText('expression', key.text, answer.text);
  }
}

export function answerText(answer: Answer): string | undefined {
  switch (answer.kind) {
    case 'choice':
      return answer.option;
    case 'multi_choice':
      return [...answer.options].sort().join(',');
    case 'true_false':
      return answer.value ? 'true' : 'false';
    case 'number':
    case 'expression':
      return normalizeAnswer(answer.text);
    case 'ink':
    case 'photo':
      return undefined;
  }
}
