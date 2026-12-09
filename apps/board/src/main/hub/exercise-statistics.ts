import type { Answer } from '@aiclass/classroom-protocol';
import type {
  ExerciseResponse,
  ExerciseStatistics,
  ResponseCounts,
  ResponseState,
} from '../../shared/exercise-statistics';
import type { Lesson, ItemState, StudentState } from './core/lesson';

const emptyCounts = (): Record<keyof ResponseCounts, number> => ({
  right: 0,
  wrong: 0,
  missing: 0,
  pending: 0,
  late: 0,
});
const rate = (counts: ResponseCounts): number | null =>
  counts.right + counts.wrong ? counts.right / (counts.right + counts.wrong) : null;
function label(answer: Answer): string {
  switch (answer.kind) {
    case 'choice':
      return answer.option.toUpperCase();
    case 'multi_choice':
      return [...answer.options].sort().join('、').toUpperCase();
    case 'true_false':
      return answer.value ? '对' : '错';
    case 'number':
    case 'expression':
      return answer.text;
    case 'ink':
      return '手写作答';
    case 'photo':
      return '照片作答';
  }
}
function eligible(item: ItemState, student: StudentState | undefined): boolean {
  if (!student) return false;
  return item.submissions.has(student.ref) || student.joinedAt <= (item.closedAt ?? Infinity);
}
function response(item: ItemState, student: StudentState | undefined): ExerciseResponse {
  const submission = student ? item.submissions.get(student.ref) : undefined;
  let state: ResponseState;
  if (!eligible(item, student)) state = 'unassigned';
  else if (item.status === 'voided') state = 'voided';
  else if (!submission) state = 'missing';
  else if (submission.lateAfterClose && (item.status !== 'revealed' || (student && item.excludedLate.has(student.ref))))
    state = 'late';
  else if (item.status !== 'revealed' || item.evidence !== 'objective') state = 'pending';
  else {
    const verdict = student ? item.verdicts?.get(student.ref) : undefined;
    state = verdict === true ? 'right' : verdict === false ? 'wrong' : 'pending';
  }
  return {
    itemId: item.itemId,
    state,
    answer: submission && item.status !== 'open' ? label(submission.answer) : null,
    elapsedMs: submission?.elapsedMs ?? null,
  };
}
function count(responses: readonly ExerciseResponse[]): ResponseCounts {
  const counts = emptyCounts();
  for (const response of responses) if (response.state in counts) counts[response.state as keyof ResponseCounts] += 1;
  return counts;
}

export function buildExerciseStatistics(
  lesson: Lesson,
  roster: readonly { readonly seat: string; readonly name: string }[],
): readonly ExerciseStatistics[] {
  const groups = new Map<string, ItemState[]>();
  for (const item of lesson.items.values()) {
    const id = item.setId ?? item.itemId;
    const group = groups.get(id) ?? [];
    group.push(item);
    groups.set(id, group);
  }
  const bySeat = new Map([...lesson.students.values()].map((student) => [student.seat, student]));
  const seats = [...new Set([...roster.map((entry) => entry.seat), ...bySeat.keys()])];
  const names = new Map(roster.map((entry) => [entry.seat, entry.name]));
  seats.sort((a, b) =>
    (bySeat.get(a)?.ref ?? `\uffffseat:${a}`).localeCompare(bySeat.get(b)?.ref ?? `\uffffseat:${b}`),
  );
  return [...groups.entries()].map(([id, items], index) => {
    const students = seats.map((seat) => {
      const student = bySeat.get(seat);
      const responses = items.map((item) => response(item, student));
      const counts = count(responses);
      const total = counts.right + counts.wrong + counts.missing + counts.pending + counts.late;
      const submitted = total - counts.missing;
      return {
        id: student?.ref ?? `seat:${seat}`,
        seat,
        name: names.get(seat) ?? '',
        assigned: items.some((item) => eligible(item, student)),
        ...counts,
        submitted,
        total,
        rate: rate(counts),
        responses,
      };
    });
    const questions = items.map((item, i) => {
      const counts = count(students.map((student) => student.responses[i]!));
      const expected = counts.right + counts.wrong + counts.missing + counts.pending + counts.late;
      return {
        itemId: item.itemId,
        position: item.position ?? i + 1,
        ...(item.item.printedNumber === undefined ? {} : { printedNumber: item.item.printedNumber }),
        stem: item.item.problem.stem,
        kind: item.item.kind,
        kp: item.item.kp,
        status: item.status,
        ...counts,
        expected,
        submitted: expected - counts.missing,
        rate: rate(counts),
      };
    });
    const counts = emptyCounts();
    for (const question of questions)
      for (const key of Object.keys(counts) as (keyof ResponseCounts)[]) counts[key] += question[key];
    const participants = students.filter((student) => student.assigned);
    return {
      id,
      number: index + 1,
      ...(items[0]!.exerciseTitle === undefined ? {} : { title: items[0]!.exerciseTitle }),
      openedAt: items[0]!.openedAt,
      questions,
      students,
      ...counts,
      participants: participants.length,
      complete: participants.filter((student) => student.total > 0 && student.submitted === student.total).length,
      partial: participants.filter((student) => student.submitted > 0 && student.submitted < student.total).length,
      notSubmitted: participants.filter((student) => student.total > 0 && student.submitted === 0).length,
      unassigned: students.length - participants.length,
      submitted: counts.right + counts.wrong + counts.pending + counts.late,
      rate: rate(counts),
    };
  });
}
