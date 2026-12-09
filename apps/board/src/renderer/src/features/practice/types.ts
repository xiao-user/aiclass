export type Status = 'correct' | 'partial' | 'wrong' | 'blank' | 'pending';

export interface CropRect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export type QuickSource = 'screenshot' | 'paper';

export interface QuestionDef {
  type: string;
  stem: string;
  choices: string[];
  answer: string;
  analysis: string[];
  difficulty: string;
  knowledge: string;
  figureUrls?: readonly string[];
  custom?: boolean;
  source?: QuickSource;
  image?: string;
  crop?: CropRect;
  label?: string;
  reference?: string;
  itemId?: string;
  voided?: boolean;
  revealed?: boolean;
  canReveal?: boolean;
  canCorrect?: boolean;
  canVoid?: boolean;
  hasKey?: boolean;
}

export interface Question extends QuestionDef {
  originalIndex: number;
  no: number;
  ai: boolean;
}

export interface Student {
  name: string;
  group: number;
  seconds: number;
  results: Status[];
  finalResults: Status[];
  seat?: string;
}

export interface StatusDef {
  key: Status;
  label: string;
  color: string;
}

export const statusDefs: StatusDef[] = [
  { key: 'correct', label: '答对', color: 'var(--color-correct)' },
  { key: 'partial', label: '部分对', color: 'var(--color-partial)' },
  { key: 'wrong', label: '答错', color: 'var(--color-wrong)' },
  { key: 'blank', label: '未提交', color: 'var(--color-blank)' },
  { key: 'pending', label: 'AI批改中', color: 'var(--color-pending)' },
];

export type Counts = Record<Status, number>;

export interface Bucket {
  key: string;
  label: string;
  color: string;
  correct?: boolean;
  names: string[];
}

export interface Submission {
  name: string;
  status: Status;
  src: string;
  baseRot: number;
  submittedAt: number;
}

export const isSingleChoice = (q: Pick<QuestionDef, 'type'>): boolean => q.type === '单选题' || q.type === '判断题';

export const answerLabel = (q: QuestionDef): string =>
  q.type === '判断题' && q.answer.length === 1 && q.choices.length > 0
    ? (q.choices[q.answer.charCodeAt(0) - 65] ?? q.answer)
    : q.answer;

export const percentage = (a: number, b: number): number => (b ? Math.round((a / b) * 100) : 0);
export const rateText = (a: number, b: number): string => (b ? `${percentage(a, b)}%` : '--');
export const rateColor = (r: number): string =>
  r >= 80 ? 'var(--color-correct)' : r >= 60 ? 'var(--color-partial)' : 'var(--color-wrong)';

export const fmtTime = (s: number): string =>
  `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;

export const fmtDuration = (s: number): string =>
  s < 60 ? `${s}秒` : `${Math.floor(s / 60)}分${String(s % 60).padStart(2, '0')}秒`;

export function countFor(students: readonly Student[], j: number): Counts {
  const c: Counts = { correct: 0, partial: 0, wrong: 0, blank: 0, pending: 0 };
  students.forEach((s) => {
    const st = s.results[j];
    if (st) c[st]++;
  });
  return c;
}

export function rangeLabel(nos: number[]): string {
  const sorted = [...nos].sort((a, b) => a - b);
  const out: string[] = [];
  for (let i = 0; i < sorted.length;) {
    let j = i;
    while (j + 1 < sorted.length && sorted[j + 1] === (sorted[j] ?? -1) + 1) j++;
    out.push(j - i >= 2 ? `${sorted[i]}–${sorted[j]}` : sorted.slice(i, j + 1).join('、'));
    i = j + 1;
  }
  return out.join('、');
}
