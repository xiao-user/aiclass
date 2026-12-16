import { describe, expect, it } from 'vitest';
import { groupForStudent } from '../src/renderer/src/features/practice/real-adapter';
import { buildReportCsv } from '../src/renderer/src/features/practice/report-export';
import type { Question, Student } from '../src/renderer/src/features/practice/types';

const sampleQuestions: Question[] = [
  {
    originalIndex: 0,
    no: 1,
    ai: false,
    type: '单选题',
    stem: '1+1=?',
    choices: ['1', '2'],
    answer: 'B',
    analysis: [],
    difficulty: '易',
    knowledge: '',
  },
  {
    originalIndex: 1,
    no: 2,
    ai: false,
    type: '判断题',
    stem: '2>1',
    choices: ['对', '错'],
    answer: '对',
    analysis: [],
    difficulty: '易',
    knowledge: '',
  },
];

const sampleStudents: Student[] = [
  {
    seat: '01',
    name: '张,三',
    group: 1,
    seconds: 25,
    results: ['correct', 'wrong'],
    finalResults: ['correct', 'wrong'],
  },
  {
    seat: '02',
    name: '=SUM(A1:A2)',
    group: 1,
    seconds: 12,
    results: ['blank', 'blank'],
    finalResults: ['blank', 'blank'],
  },
];

describe('report CSV export', () => {
  it('emits UTF-8 BOM, neutralizes spreadsheet formulas, and computes accuracy', () => {
    const csv = buildReportCsv({ title: '数学检测', questions: sampleQuestions, students: sampleStudents });
    expect(csv.startsWith('\uFEFF')).toBe(true);
    const lines = csv.slice(1).trim().split('\r\n');
    expect(lines[0]).toBe('座号,小组,姓名,正确率,答对数,已判题数,第1题(单选题),第2题(判断题)');
    expect(lines[1]).toBe('01,第1小组,"张,三",50%,1,2,对,错');
    expect(lines[2]).toBe("02,第1小组,'=SUM(A1:A2),—,0,0,未提交,未提交");
  });

  it('assigns students deterministically to 6-person groups by seat or index', () => {
    expect(groupForStudent('1', 0)).toBe(1);
    expect(groupForStudent('6', 5)).toBe(1);
    expect(groupForStudent('7', 6)).toBe(2);
    expect(groupForStudent(undefined, 12)).toBe(3);
  });
});
