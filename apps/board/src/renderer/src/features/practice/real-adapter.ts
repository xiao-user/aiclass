import type { AnswerKey, ItemKind } from '@aiclass/classroom-protocol';
import type { ItemView, LessonView } from '../../../../shared/board-view';
import type { ItemDraftInput } from '../../../../shared/commands';
import type { ExerciseResponse, ExerciseStatistics, ResponseState } from '../../../../shared/exercise-statistics';
import type { PreparedFolderSummary } from '../../../../shared/prepared';
import { type Bucket, type Counts, type Question, type Status, type Student, countFor, statusDefs } from './types';

export const KIND_LABEL: Record<ItemKind, string> = {
  choice: '单选题',
  multi_choice: '多选题',
  true_false: '判断题',
  number: '数值题',
  expression: '式子题',
  subjective: '简答题',
};

export function formatAnswerKey(key: AnswerKey): string {
  if (key.kind === 'none') return '只看分布';
  return key.answerLabel;
}

export function formatDraftStem(draft: ItemDraftInput, index: number): string {
  if (draft.stem.trim()) return draft.stem.trim();
  if (draft.figureUrls.length > 0) return `截图题 ${draft.printedNumber ?? index + 1}`;
  return `第 ${draft.printedNumber ?? index + 1} 题（无题练习）`;
}

export function formatTimestamp(ms: number): string {
  if (!ms) return '';
  const d = new Date(ms);
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

function mapState(state: ResponseState): Status {
  switch (state) {
    case 'right':
      return 'correct';
    case 'wrong':
      return 'wrong';
    case 'pending':
      return 'pending';
    case 'late':
      return 'partial';
    case 'missing':
    case 'voided':
    case 'unassigned':
      return 'blank';
  }
}

export interface AdaptedExerciseReport {
  readonly title: string;
  readonly questions: Question[];
  readonly students: Student[];
  readonly counts: Counts[];
  readonly itemById: ReadonlyMap<string, ItemView>;
  readonly exercise: ExerciseStatistics;
}

export function groupForStudent(seat: string | undefined, index: number, groupSize = 6): number {
  const parsed = seat ? Number.parseInt(seat.replace(/\D+/g, ''), 10) : Number.NaN;
  const zeroBased = Number.isFinite(parsed) && parsed > 0 ? parsed - 1 : index;
  return Math.floor(zeroBased / groupSize) + 1;
}

export function adaptExerciseReport(exercise: ExerciseStatistics, items: readonly ItemView[]): AdaptedExerciseReport {
  const itemById = new Map(items.map((item) => [item.itemId, item]));
  const questions: Question[] = exercise.questions.map((eq, idx) => {
    const item = itemById.get(eq.itemId);
    const choices = item
      ? item.options.map((opt) => (opt.text.trim() ? `${opt.key.toUpperCase()}. ${opt.text}` : opt.key.toUpperCase()))
      : [];
    const answer = item ? item.key.label : '';
    return {
      originalIndex: idx,
      no: eq.printedNumber ?? eq.position ?? idx + 1,
      type: KIND_LABEL[eq.kind] ?? eq.kind,
      stem: eq.stem || (item?.figureUrls.length ? '' : `第 ${eq.printedNumber ?? eq.position ?? idx + 1} 题`),
      choices,
      answer,
      analysis: [],
      difficulty: '',
      knowledge: eq.kp.join('、'),
      figureUrls: item?.figureUrls ?? [],
      ai: false,
      itemId: eq.itemId,
      voided: eq.status === 'voided',
      revealed: eq.status === 'revealed',
      canReveal: eq.status === 'closed',
      canCorrect: eq.status === 'revealed' && eq.kind !== 'subjective',
      canVoid: eq.status !== 'voided',
      hasKey: item ? item.key.label !== '' : false,
    };
  });

  const students: Student[] = exercise.students.map((st, idx) => {
    const byItem = new Map<string, ExerciseResponse>(st.responses.map((r) => [r.itemId, r]));
    const results: Status[] = exercise.questions.map((eq) => {
      const resp = byItem.get(eq.itemId);
      return resp ? mapState(resp.state) : 'blank';
    });
    const elapsedValues = st.responses
      .map((r) => r.elapsedMs)
      .filter((v): v is number => typeof v === 'number' && v > 0);
    const totalSeconds = elapsedValues.length ? Math.round(elapsedValues.reduce((a, b) => a + b, 0) / 1000) : 0;
    return {
      name: st.name,
      seat: st.seat,
      group: groupForStudent(st.seat, idx),
      seconds: totalSeconds,
      results,
      finalResults: results,
    };
  });

  const counts = questions.map((_, j) => countFor(students, j));

  return {
    title: exercise.title?.trim() || `第 ${exercise.number} 轮练习`,
    questions,
    students,
    counts,
    itemById,
    exercise,
  };
}

export function makeRealDetailBuckets(report: AdaptedExerciseReport, index: number): Bucket[] {
  const q = report.questions[index];
  const eq = report.exercise.questions[index];
  if (!q || !eq) return [];
  const item = report.itemById.get(eq.itemId);
  const color = (k: Status) => statusDefs.find((s) => s.key === k)!.color;

  if (item && (item.kind === 'choice' || item.kind === 'multi_choice' || item.kind === 'true_false')) {
    const byAnswer = new Map<string, string[]>();
    const missing: string[] = [];
    for (const st of report.exercise.students) {
      const resp = st.responses.find((r) => r.itemId === eq.itemId);
      if (!resp || resp.state === 'missing' || resp.state === 'unassigned' || !resp.answer) {
        missing.push(st.name);
      } else {
        const key = resp.answer.toUpperCase();
        const list = byAnswer.get(key) ?? [];
        list.push(st.name);
        byAnswer.set(key, list);
      }
    }
    const buckets: Bucket[] = [];
    if (item.kind === 'true_false') {
      const tfKeys = [
        { key: 'TRUE', label: '对' },
        { key: 'FALSE', label: '错' },
      ];
      for (const opt of tfKeys) {
        const names = byAnswer.get(opt.key) ?? byAnswer.get(opt.label) ?? [];
        const isCorrect = item.key.label === opt.label;
        buckets.push({
          key: opt.label,
          label: opt.label,
          color: color(isCorrect ? 'correct' : 'wrong'),
          correct: isCorrect,
          names,
        });
      }
    } else if (item.options.length > 0) {
      const correctKeys = item.key.label
        .toUpperCase()
        .split(/[、,\s]+/)
        .filter(Boolean);
      for (const opt of item.options) {
        const letter = opt.key.toUpperCase();
        const isCorrect = correctKeys.includes(letter);
        buckets.push({
          key: letter,
          label: letter,
          color: color(isCorrect ? 'correct' : 'wrong'),
          correct: isCorrect,
          names: byAnswer.get(letter) ?? [],
        });
        byAnswer.delete(letter);
      }
      for (const [extra, names] of byAnswer.entries()) {
        buckets.push({
          key: extra,
          label: extra,
          color: color('wrong'),
          names,
        });
      }
    }
    if (buckets.length > 0) {
      buckets.push({ key: 'blank', label: '未提交', color: color('blank'), names: missing });
      return buckets;
    }
  }

  const c = report.counts[index] ?? { correct: 0, partial: 0, wrong: 0, blank: 0, pending: 0 };
  return statusDefs
    .filter((x) => (x.key !== 'pending' || c.pending > 0) && (x.key !== 'partial' || c.partial > 0))
    .map((x) => ({
      ...x,
      names: report.students.filter((s) => s.results[index] === x.key).map((s) => s.name),
    }));
}

export function openItemsOf(lesson: LessonView | null): readonly ItemView[] {
  if (!lesson || lesson.ended) return [];
  return lesson.items.filter((item) => item.status === 'open');
}

export function matchingRunForFolder(
  folder: PreparedFolderSummary,
  exercises: readonly ExerciseStatistics[],
): ExerciseStatistics | undefined {
  for (let i = exercises.length - 1; i >= 0; i--) {
    const ex = exercises[i];
    if (ex && ex.title?.trim() === folder.name.trim()) return ex;
  }
  return undefined;
}
