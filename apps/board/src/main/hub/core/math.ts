// 学生写的数值、题库的答案键（可能是 LaTeX）→ 数值。
// 规则照网关 tutor/answers.py 的 parse_student_number、harness/tools/mathtools.py 的 normalize_math，
// 由契约样例里的判分用例约束（packages/classroom-protocol/contract）。
// 只认数字、四则、乘方、括号、根号、π 和几个函数；出现变量就不算数值（式子题要联网让网关判）。
// 统一写法和求值在 shared/expression.ts（画布的函数图也用）。

import { MAX_LENGTH, evaluateTokens, normalizeMath, tokenize } from '../../../shared/expression';

export { normalizeMath };

/** 全角转半角、统一负号、去空格、转小写（同网关 normalize_answer）。 */
export function normalizeAnswer(raw: string): string {
  let out = '';
  for (const char of raw.trim()) {
    const code = char.codePointAt(0)!;
    if (code >= 0xff01 && code <= 0xff5e) out += String.fromCodePoint(code - 0xfee0);
    else if (code === 0x2212 || code === 0x2014) out += '-';
    else if (code === 0x3002) out += '.';
    else if (code !== 0x20 && code !== 0x3000) out += char;
  }
  return out.toLowerCase();
}

/** 算出一个不含变量的式子；有变量、写法不认识、结果不是有限数时返回 undefined。 */
export function evaluateNumber(text: string): number | undefined {
  const s = normalizeMath(text);
  if (s === '' || s.length > MAX_LENGTH || !/^[0-9a-zA-Z+\-*/^().\s]*$/.test(s)) return undefined;
  if (/\^\s*\(?\s*\d{3,}/.test(s) || /\d{16,}/.test(s)) return undefined;
  const tokens = tokenize(s);
  if (tokens === undefined) return undefined;
  const value = evaluateTokens(tokens);
  return value !== undefined && Number.isFinite(value) ? value : undefined;
}

const DECIMAL = /^[+-]?\d+(?:\.\d+)?$/;
const FRACTION = /^(-?\d+(?:\.\d+)?)\/(\d+(?:\.\d+)?)$/;
const UNIT_TAIL = /(?:[米厘分毫千公里元角度个人块平方立升克秒时天岁次本件只条张辆顷吨斤]+|cm|mm|km|kg|m|g|s|h)$/;

function scalarNumber(text: string): number | undefined {
  if (DECIMAL.test(text)) {
    const value = Number(text);
    return Number.isFinite(value) ? value : undefined;
  }
  const fraction = FRACTION.exec(text);
  if (fraction !== null) {
    const denominator = Number(fraction[2]);
    return denominator === 0 ? undefined : Number(fraction[1]) / denominator;
  }
  return evaluateNumber(text);
}

function isClose(a: number, b: number): boolean {
  return Math.abs(a - b) <= Math.max(1e-9 * Math.max(Math.abs(a), Math.abs(b)), 1e-9);
}

/**
 * 学生写的数值或"算式 = 结果"；等式链每一段都要相等，不从一串里挑最后一个数（同网关 _numeric_attempt）。
 * recognized = 读得懂；value = undefined 且 recognized 表示读懂了但前后矛盾（算错了）。
 */
export function numericAttempt(raw: string): { recognized: boolean; value: number | undefined } {
  const text = normalizeAnswer(raw)
    .replace(/^\$+|\$+$/g, '')
    .replace(UNIT_TAIL, '');
  if (text === '' || text.length > MAX_LENGTH) return { recognized: false, value: undefined };
  let parts = text.split('=');
  if (parts.length > 1 && /^[a-z]$/.test(parts[0]!)) parts = parts.slice(1);
  if (parts.length > 8) return { recognized: false, value: undefined };
  const values = parts.map(scalarNumber);
  if (values.length === 0 || values.some((value) => value === undefined))
    return { recognized: false, value: undefined };
  const last = values[values.length - 1]!;
  if (values.some((value) => !isClose(value!, last))) return { recognized: true, value: undefined };
  return { recognized: true, value: last };
}

export function parseStudentNumber(raw: string): number | undefined {
  return numericAttempt(raw).value;
}
