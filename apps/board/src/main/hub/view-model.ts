import type { Answer, AnswerKey } from '@aiclass/classroom-protocol';
import QRCode from 'qrcode';
import type { BoardView, ItemView, LessonReport, StudentTile } from '../../shared/board-view';
import type { StudentRef } from './core/events';
import { answerText } from './core/judge';
import type { ItemState, Lesson } from './core/lesson';
import type { HubService } from './service';
import { buildExerciseStatistics } from './exercise-statistics';

export const SCREEN_LIMIT_MS = 13.5 * 60 * 1000;
const DISTRIBUTION_ROWS = 6;

let qrCache: { text: string; rows: string[] } | undefined;

export function qrRows(text: string): string[] {
  if (qrCache?.text === text) return qrCache.rows;
  const { modules } = QRCode.create(text, { errorCorrectionLevel: 'M' });
  const rows: string[] = [];
  for (let y = 0; y < modules.size; y += 1) {
    let row = '';
    for (let x = 0; x < modules.size; x += 1) row += modules.get(x, y) ? '1' : '0';
    rows.push(row);
  }
  qrCache = { text, rows };
  return rows;
}

function median(values: number[]): number {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2 === 1 ? sorted[mid]! : (sorted[mid - 1]! + sorted[mid]!) / 2;
}

function keyLabel(key: AnswerKey): string {
  if (key.answerLabel !== '') return key.answerLabel;
  switch (key.kind) {
    case 'choice':
      return key.option.toUpperCase();
    case 'multi_choice':
      return key.options.map((option) => option.toUpperCase()).join('、');
    case 'true_false':
      return key.value ? '对' : '错';
    case 'number':
    case 'expression':
      return key.text;
    case 'none':
      return '不判分';
  }
}

function answerLabel(answer: Answer): string {
  switch (answer.kind) {
    case 'choice':
      return answer.option.toUpperCase();
    case 'multi_choice':
      return [...answer.options]
        .sort()
        .map((option) => option.toUpperCase())
        .join('+');
    case 'true_false':
      return answer.value ? '对' : '错';
    case 'number':
    case 'expression':
      return answer.text.trim();
    case 'ink':
      return '手写';
    case 'photo':
      return '照片';
  }
}

function distributionOf(item: ItemState): ItemView['distribution'] {
  if (item.status === 'open' || item.item.kind === 'subjective') return null;
  const counts = new Map<string, { label: string; count: number; correct: boolean | null }>();
  if (item.item.kind === 'choice') {
    for (const option of item.item.problem.options)
      counts.set(option.key, { label: option.key.toUpperCase(), count: 0, correct: null });
  }
  if (item.item.kind === 'true_false') {
    counts.set('true', { label: '对', count: 0, correct: null });
    counts.set('false', { label: '错', count: 0, correct: null });
  }
  for (const [ref, submission] of item.submissions) {
    const key = answerText(submission.answer) ?? answerLabel(submission.answer);
    const entry = counts.get(key) ?? { label: answerLabel(submission.answer), count: 0, correct: null };
    entry.count += 1;
    if (item.status === 'revealed' && item.evidence === 'objective') {
      const verdict = item.verdicts?.get(ref);
      if (verdict !== undefined && verdict !== null) entry.correct = verdict;
    }
    counts.set(key, entry);
  }
  const rows = [...counts.values()];
  if (item.item.kind === 'choice' || item.item.kind === 'true_false') return rows;
  rows.sort((a, b) => b.count - a.count);
  if (rows.length <= DISTRIBUTION_ROWS) return rows;
  const rest = rows.slice(DISTRIBUTION_ROWS - 1).reduce((sum, row) => sum + row.count, 0);
  return [...rows.slice(0, DISTRIBUTION_ROWS - 1), { label: '其他写法', count: rest, correct: null }];
}

function itemView(item: ItemState, lesson: Lesson, label: (ref: StudentRef) => string): ItemView {
  const verdicts = item.verdicts;
  const joined = [...lesson.students.values()]
    .filter((student) => item.submissions.has(student.ref) || student.joinedAt <= (item.closedAt ?? Infinity))
    .map((student) => student.ref);
  let right = 0;
  let wrong = 0;
  for (const ref of joined) {
    const verdict = item.evidence === 'objective' ? verdicts?.get(ref) : null;
    if (verdict === true) right += 1;
    else if (verdict === false) wrong += 1;
  }
  return {
    itemId: item.itemId,
    kind: item.item.kind,
    ...(item.item.printedNumber === undefined ? {} : { printedNumber: item.item.printedNumber }),
    source: item.item.source,
    stem: item.item.problem.stem,
    options: item.item.problem.options,
    figureUrls: item.item.problem.figures.map((figure) => figure.url),
    kp: item.item.kp,
    status: item.status,
    ...(item.exerciseTitle === undefined ? {} : { exerciseTitle: item.exerciseTitle }),
    setId: item.setId ?? null,
    position: item.position ?? null,
    openedAt: item.openedAt,
    timerEndsAt: item.timerEndsAt ?? null,
    submitted: item.submissions.size,
    late: [...item.submissions.values()].filter((submission) => submission.lateAfterClose).length,
    excludedLate:
      item.status === 'revealed'
        ? item.excludedLate.size
        : [...item.submissions.values()].filter((submission) => submission.lateAfterClose).length,
    distribution: distributionOf(item),
    result: item.status === 'revealed' ? { right, wrong, ungraded: item.submissions.size - right - wrong } : null,
    evidence: item.evidence ?? null,
    key: { label: keyLabel(item.key), status: item.key.keyStatus },
    corrections: item.corrections,
    aiGenerated: item.item.aiGenerated,
    privateLists: {
      missing: joined.filter((ref) => !item.submissions.has(ref)).map(label),
      wrong: joined.filter((ref) => item.evidence === 'objective' && verdicts?.get(ref) === false).map(label),
      late: [...item.submissions.entries()]
        .filter(([, submission]) => submission.lateAfterClose)
        .map(([ref]) => ({ ref, label: label(ref) })),
    },
  };
}

export function buildLessonItems(lesson: Lesson, nameOf: (seat: string) => string): ItemView[] {
  const label = (ref: StudentRef) => {
    const student = lesson.students.get(ref);
    return student === undefined ? ref : `${student.seat} ${nameOf(student.seat)}`;
  };
  return [...lesson.items.values()].map((item) => itemView(item, lesson, label));
}

export function buildBoardView(
  hub: HubService,
  now: number,
  resumable: boolean,
  lastCapture: BoardView['lastCapture'] = null,
  gateway: BoardView['gateway'] = null,
): BoardView {
  const roster = hub.classStore.roster;
  const lesson = hub.lesson;
  const nameOf = (seat: string) => hub.classStore.nameOf(seat) ?? '';
  const base = {
    gateway,
    hub: { port: hub.port, addresses: hub.addresses(), fingerprint: hub.fingerprint },
    roster: {
      ...(hub.classStore.roster.school === undefined ? {} : { school: hub.classStore.roster.school }),
      ...(hub.classStore.roster.grade === undefined ? {} : { grade: hub.classStore.roster.grade }),
      className: roster.className,
      students: roster.students.map((student) => ({
        ...student,
        bound: hub.classStore.bindingBySeat(student.seat) !== undefined,
      })),
    },
    resumable: lesson === undefined || lesson.ended ? resumable : false,
    lastCapture,
    now,
  };
  if (lesson === undefined) return { ...base, lesson: null };

  const bySeat = new Map([...lesson.students.values()].map((student) => [student.seat, student]));
  const openItems = lesson.openItemList();
  const students: StudentTile[] = roster.students.map((entry) => {
    const student = bySeat.get(entry.seat);
    return {
      seat: entry.seat,
      name: entry.name,
      ref: student?.ref ?? null,
      online: student !== undefined && hub.isConnected(student.ref),
      presence: student?.presence ?? null,
      page: student?.page ?? null,
      hand: student?.hand ?? false,
      stuck: student?.stuck ?? false,
      platform: student?.platform ?? null,
      submittedOpen: student === undefined ? 0 : openItems.filter((item) => item.submissions.has(student.ref)).length,
      openCount: openItems.length,
    };
  });
  const active = [...lesson.students.values()].map(
    (student) => student.activeMs + (student.presence === 'active' && !lesson.ended ? now - student.presenceSince : 0),
  );
  const medianActive = median(active);
  const buzz = lesson.buzzHistory.at(-1);
  const pick = lesson.picks.at(-1);
  const pickStudent = pick === undefined ? undefined : lesson.students.get(pick.ref);
  const viewing = [...lesson.views.values()][0];
  const viewingStudent = viewing === undefined ? undefined : lesson.students.get(viewing);
  const winner = buzz?.winner === undefined ? undefined : lesson.students.get(buzz.winner);
  const link = hub.joinLink() ?? null;

  return {
    ...base,
    lesson: {
      statisticsRevision: lesson.statisticsRevision,
      lessonId: lesson.lessonId,
      title: lesson.title ?? null,
      startedAt: lesson.startedAt,
      ended: lesson.ended,
      joinLink: link,
      qr: link === null ? null : qrRows(link),
      focus: { mode: lesson.focus.mode, message: lesson.focus.message ?? null },
      timer: lesson.timer === undefined ? null : { endsAt: lesson.timer.endsAt, label: lesson.timer.label ?? null },
      students,
      pending: hub.pendingJoins().map((pending) => ({
        pendingId: pending.pendingId,
        seat: pending.seat,
        name: hub.classStore.nameOf(pending.seat) ?? null,
        rebind: pending.rebind,
      })),
      items: buildLessonItems(lesson, nameOf),
      buzz:
        buzz === undefined
          ? null
          : {
              buzzId: buzz.buzzId,
              phase: buzz.outcome !== undefined ? 'closed' : now < buzz.armAt ? 'arming' : 'open',
              armAt: buzz.armAt,
              closesAt: buzz.closesAt,
              outcome: buzz.outcome ?? null,
              winner: winner === undefined ? null : { seat: winner.seat, name: nameOf(winner.seat) },
              eligible: buzz.eligible.size,
            },
      lastPick:
        pickStudent === undefined ? null : { seat: pickStudent.seat, name: nameOf(pickStudent.seat), at: pick!.at },
      viewing:
        viewingStudent === undefined
          ? null
          : { ref: viewingStudent.ref, seat: viewingStudent.seat, name: nameOf(viewingStudent.seat) },
      share:
        lesson.share === undefined
          ? null
          : {
              seats: lesson.share.refs.map((ref) => lesson.students.get(ref)?.seat ?? ''),
              anonymous: lesson.share.anonymous,
            },
      projecting: lesson.scene?.kind === 'image',
      counts: {
        roster: roster.students.length,
        joined: lesson.students.size,
        online: students.filter((student) => student.online).length,
        hands: students.filter((student) => student.hand).length,
        stuck: students.filter((student) => student.stuck).length,
      },
      screenTime: { medianActiveMs: medianActive, overLimit: medianActive > SCREEN_LIMIT_MS },
    },
  };
}

export function buildReport(hub: HubService): LessonReport | null {
  const lesson = hub.lesson;
  if (lesson === undefined) return null;
  const graded = [...lesson.items.values()].filter(
    (item) => item.status === 'revealed' && item.evidence === 'objective',
  );
  const kps = [...new Set(graded.flatMap((item) => item.item.kp))].sort();
  const students = [...lesson.students.values()].sort((a, b) => Number(a.seat) - Number(b.seat));
  const kpTotals = new Map<string, [number, number]>();
  const rows = students.map((student) => ({
    seat: student.seat,
    name: hub.classStore.nameOf(student.seat) ?? '',
    cells: kps.map((kp) => {
      let right = 0;
      let total = 0;
      for (const item of graded) {
        if (!item.item.kp.includes(kp)) continue;
        const verdict = item.verdicts?.get(student.ref);
        if (verdict === null || verdict === undefined) continue;
        total += 1;
        if (verdict) right += 1;
      }
      const sum = kpTotals.get(kp) ?? [0, 0];
      kpTotals.set(kp, [sum[0] + right, sum[1] + total]);
      return total === 0 ? null : ([right, total] as const);
    }),
  }));
  const weakest = [...kpTotals.entries()]
    .filter(([, [, total]]) => total > 0)
    .map(([kp, [right, total]]) => ({ kp, rate: right / total }))
    .sort((a, b) => a.rate - b.rate)[0];
  return {
    exercises: buildExerciseStatistics(lesson, hub.classStore.roster.students),
    title: lesson.title ?? null,
    startedAt: lesson.startedAt,
    endedAt: lesson.endedAt ?? null,
    joined: lesson.students.size,
    items: [...lesson.items.values()]
      .filter((item) => item.status !== 'voided')
      .map((item) => {
        let right = 0;
        let wrong = 0;
        for (const verdict of item.evidence === 'objective' ? (item.verdicts?.values() ?? []) : []) {
          if (verdict === true) right += 1;
          else if (verdict === false) wrong += 1;
        }
        return {
          itemId: item.itemId,
          stem: item.item.problem.stem,
          kind: item.item.kind,
          submitted: item.submissions.size,
          right,
          wrong,
          rate: right + wrong === 0 ? null : right / (right + wrong),
          kp: item.item.kp,
        };
      }),
    heatmap: { kps, rows },
    weakest: weakest ?? null,
  };
}
