import type { Question, Status, Student } from './types';

const STATUS_TEXT: Record<Status, string> = {
  correct: '对',
  partial: '部分对/迟交',
  wrong: '错',
  blank: '未提交',
  pending: '待判定',
};

function escapeCsvCell(value: string | number): string {
  const raw = String(value);
  const safe = /^[=+\-@\t\r]/.test(raw) ? `'${raw}` : raw;
  return /[",\r\n]/.test(safe) ? `"${safe.replaceAll('"', '""')}"` : safe;
}

export function buildReportCsv(report: {
  readonly title: string;
  readonly questions: readonly Question[];
  readonly students: readonly Student[];
}): string {
  const headers = [
    '座号',
    '小组',
    '姓名',
    '正确率',
    '答对数',
    '已判题数',
    ...report.questions.map((q) => `第${q.no}题(${q.type})`),
  ];
  const rows: string[][] = [headers];

  for (const student of report.students) {
    const judged = student.finalResults.filter((s) => s === 'correct' || s === 'wrong' || s === 'partial').length;
    const right = student.finalResults.filter((s) => s === 'correct').length;
    const rate = judged > 0 ? `${Math.round((right / judged) * 100)}%` : '—';
    rows.push([
      student.seat ?? '',
      student.group > 0 ? `第${student.group}小组` : '',
      student.name,
      rate,
      String(right),
      String(judged),
      ...report.questions.map((_, index) => STATUS_TEXT[student.finalResults[index] ?? 'blank']),
    ]);
  }

  return `\uFEFF${rows.map((row) => row.map(escapeCsvCell).join(',')).join('\r\n')}\r\n`;
}

export function reportCsvFilename(title: string): string {
  return `${(title.trim() || '练习报告').replace(/[\\/:*?"<>|]/g, '_')}.csv`;
}
