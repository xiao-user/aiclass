import { MAX_LENGTH, evaluateTokens, normalizeMath, tokenize } from '../../../shared/expression';

export { normalizeMath };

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
