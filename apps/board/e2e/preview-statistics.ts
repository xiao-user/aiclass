import { mkdirSync, mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import WebSocket from 'ws';
import { _electron as electron, type Page } from 'playwright-core';
import type { Answer, ClientFrame, HubFrame } from '@aiclass/classroom-protocol';
import type { BoardView } from '../src/shared/board-view';
import type { BoardCommand, ItemDraftInput } from '../src/shared/commands';
import { parseJoinLink } from '../src/main/hub/net/join-link';

const sleep = (ms: number) => new Promise((done) => setTimeout(done, ms));
async function state(page: Page, predicate: (view: BoardView) => boolean) {
  for (let attempt = 0; attempt < 200; attempt++) {
    const view = await page.evaluate(() => window.board.getView());
    if (predicate(view)) return view;
    await sleep(50);
  }
  throw new Error('演示课堂未进入预期状态');
}
async function command(page: Page, value: BoardCommand) {
  const result = await page.evaluate((value) => window.board.command(value), value);
  if (!result.ok) throw new Error(result.error);
}

const base = {
  source: 'teacher',
  difficulty: 1,
  aiGenerated: false,
  figureUrls: [],
} as const;
const rosterSize = 32;
const rosterNames = [
  '林知夏',
  '顾明远',
  '周予安',
  '陈思齐',
  '许嘉禾',
  '沈星澜',
  '李沐辰',
  '王雨桐',
  '赵一诺',
  '孙嘉宁',
  '吴清和',
  '郑可欣',
  '冯亦舟',
  '韩若溪',
  '杨奕晨',
  '朱语彤',
  '何景澄',
  '高书瑶',
  '罗嘉树',
  '谢安然',
  '宋知远',
  '唐若宁',
  '徐子墨',
  '胡可悦',
  '郭承宇',
  '马诗涵',
  '蒋一航',
  '杜念初',
  '叶清妍',
  '程慕白',
  '余思源',
  '潘梓涵',
] as const;
const templates: readonly ItemDraftInput[] = [
  {
    ...base,
    kind: 'choice',
    problemId: 'fraction',
    problemType: 'choice',
    stem: '计算 $\\frac{1}{2}+\\frac{1}{2}$，结果是（　）。',
    options: [
      { key: 'a', text: '0' },
      { key: 'b', text: '1' },
      { key: 'c', text: '$\\frac{1}{4}$' },
      { key: 'd', text: '2' },
    ],
    kp: ['m7a-rational-ops'],
    key: { kind: 'choice', option: 'b', answerLabel: 'B', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'choice',
    problemId: 'linear',
    problemType: 'choice',
    stem: '已知一次函数 $y=2x+1$，当 $x=1$ 时，$y$ 的值为（　）。',
    options: [
      { key: 'a', text: '1' },
      { key: 'b', text: '2' },
      { key: 'c', text: '3' },
      { key: 'd', text: '4' },
    ],
    kp: ['m8b-linear-function'],
    key: { kind: 'choice', option: 'c', answerLabel: 'C', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'multi_choice',
    problemId: 'points',
    problemType: 'choice',
    stem: '下列哪些点在直线 $y=2x+1$ 上？',
    options: [
      { key: 'a', text: '$(0,1)$' },
      { key: 'b', text: '$(1,2)$' },
      { key: 'c', text: '$(2,5)$' },
      { key: 'd', text: '$(-1,1)$' },
    ],
    kp: ['m8b-linear-function'],
    key: { kind: 'multi_choice', options: ['a', 'c'], answerLabel: 'A、C', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'number',
    problemId: 'triangle',
    problemType: 'fill',
    stem: '直角三角形的两条直角边长分别是 $3\\,\\mathrm{cm}$、$4\\,\\mathrm{cm}$，斜边长为多少厘米？',
    options: [],
    kp: ['m8b-pythagorean'],
    key: { kind: 'number', text: '5', answerLabel: '5', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'expression',
    problemId: 'expression',
    problemType: 'fill',
    stem: '写出经过点 $(0,1)$ 和 $(1,3)$ 的直线解析式。本题先收集不同写法，暂不判定。',
    options: [],
    kp: ['m8b-linear-function'],
    key: { kind: 'none', answerLabel: '不判分', keyStatus: 'unconfirmed' },
  },
  {
    ...base,
    kind: 'true_false',
    problemId: 'parallel',
    problemType: 'choice',
    stem: '同一平面内，垂直于同一条直线的两条直线互相平行。',
    options: [],
    kp: ['m7b-parallel-lines'],
    key: { kind: 'true_false', value: true, answerLabel: '对', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'choice',
    problemId: 'polygon',
    problemType: 'choice',
    stem: '一个正多边形的每个内角都是 $120^\\circ$，它是（　）边形。',
    options: [
      { key: 'a', text: '四' },
      { key: 'b', text: '五' },
      { key: 'c', text: '六' },
      { key: 'd', text: '八' },
    ],
    kp: ['m8a-triangle'],
    key: { kind: 'choice', option: 'c', answerLabel: 'C', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'number',
    problemId: 'negative-fractions',
    problemType: 'fill',
    stem: '计算 $-\\frac{3}{4}\\div\\frac{1}{4}+2$。',
    options: [],
    kp: ['m7a-rational-ops'],
    key: { kind: 'number', text: '-1', answerLabel: '−1', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'choice',
    problemId: 'line-intersection',
    problemType: 'choice',
    stem: '直线 $y=3x-2$ 与 $y=-x+6$ 相交，交点坐标是（　）。',
    options: [
      { key: 'a', text: '$(2,4)$' },
      { key: 'b', text: '$(4,2)$' },
      { key: 'c', text: '$(2,6)$' },
      { key: 'd', text: '$(3,7)$' },
    ],
    kp: ['m8b-linear-function'],
    key: { kind: 'choice', option: 'a', answerLabel: 'A', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'multi_choice',
    problemId: 'right-triangle',
    problemType: 'choice',
    stem: '下列哪几组长度可以组成直角三角形？',
    options: [
      { key: 'a', text: '$5, 12, 13$' },
      { key: 'b', text: '$4, 5, 6$' },
      { key: 'c', text: '$6, 8, 10$' },
      { key: 'd', text: '$7, 8, 9$' },
    ],
    kp: ['m8b-pythagorean'],
    key: { kind: 'multi_choice', options: ['a', 'c'], answerLabel: 'A、C', keyStatus: 'teacher_confirmed' },
  },
  {
    ...base,
    kind: 'true_false',
    problemId: 'negative-slope',
    problemType: 'choice',
    stem: '在一次函数 $y=-3x+2$ 中，$y$ 随 $x$ 的增大而增大。',
    options: [],
    kp: ['m8b-linear-function'],
    key: { kind: 'true_false', value: false, answerLabel: '错', keyStatus: 'teacher_confirmed' },
  },
];

type RunPlan = {
  readonly key: string;
  readonly label: string;
  readonly templates: readonly ItemDraftInput[];
  readonly participants: number;
  readonly accuracyTargets: readonly number[];
  readonly submittedFor: (student: number) => number;
  readonly voided?: number;
  readonly late?: { readonly student: number; readonly question: number };
};
const runs: readonly RunPlan[] = [
  {
    key: 'warmup',
    label: '基础热身',
    templates: [templates[0]!, templates[5]!, templates[6]!],
    participants: 12,
    accuracyTargets: [96, 91, 78],
    submittedFor: (student) => (student < 10 ? 3 : student === 10 ? 2 : 1),
  },
  {
    key: 'function',
    label: '函数与勾股',
    templates: [templates[1]!, templates[10]!, templates[2]!, templates[3]!, templates[8]!],
    participants: 18,
    accuracyTargets: [92, 79, 53, 85, 58],
    submittedFor: (student) => (student < 11 ? 5 : student < 15 ? 4 : student < 17 ? 2 : 0),
  },
  {
    key: 'geometry',
    label: '图形与推理',
    templates: [templates[5]!, templates[6]!, templates[3]!, templates[9]!, templates[0]!, templates[7]!],
    participants: 22,
    accuracyTargets: [88, 52, 94, 64, 93, 75],
    submittedFor: (student) => (student < 16 ? 6 : student < 20 ? 4 : student === 20 ? 2 : 0),
  },
  {
    key: 'challenge',
    label: '易错题专项',
    templates: [templates[7]!, templates[8]!, templates[2]!, templates[10]!, templates[9]!, templates[4]!],
    participants: 26,
    accuracyTargets: [69, 42, 51, 82, 58, 0],
    submittedFor: (student) => (student < 12 ? 6 : student < 19 ? 4 : student < 23 ? 2 : 0),
  },
  {
    key: 'mixed',
    label: '综合巩固',
    templates: [
      templates[0]!,
      templates[5]!,
      templates[1]!,
      templates[2]!,
      templates[4]!,
      templates[3]!,
      templates[8]!,
      templates[9]!,
      templates[6]!,
    ],
    participants: 30,
    accuracyTargets: [94, 90, 85, 57, 0, 91, 50, 73, 0],
    submittedFor: (student) => (student < 17 ? 9 : student < 22 ? 7 : student < 27 ? 4 : student === 27 ? 2 : 0),
    voided: 8,
    late: { student: 29, question: 3 },
  },
];
function draftsFor(run: RunPlan): ItemDraftInput[] {
  return run.templates.map((template, index) => ({
    ...template,
    problemId: `demo-${run.key}-${index + 1}`,
  }));
}
function submitsOnTime(run: RunPlan, question: number, student: number) {
  return (question + student) % run.templates.length < run.submittedFor(student);
}

function isCorrect(run: RunPlan, runIndex: number, question: number, student: number) {
  return (runIndex * 17 + question * 23 + student * 37) % 100 < run.accuracyTargets[question]!;
}

function answerFor(draft: ItemDraftInput, correct: boolean, student: number): Answer {
  switch (draft.key.kind) {
    case 'choice': {
      const expected = draft.key.option;
      const distractors = draft.options.filter((item) => item.key !== expected);
      const option = correct ? expected : distractors[student % distractors.length]!.key;
      return { kind: 'choice', option };
    }
    case 'multi_choice': {
      const selected = [...draft.key.options];
      const distractors = draft.options.filter((item) => !selected.includes(item.key));
      const wrong = distractors[student % distractors.length]!.key;
      const options = correct ? selected : [[selected[0]!], [selected[1]!, wrong], [...selected, wrong]][student % 3]!;
      return { kind: 'multi_choice', options };
    }
    case 'true_false':
      return { kind: 'true_false', value: correct ? draft.key.value : !draft.key.value };
    case 'number':
      return {
        kind: 'number',
        text: correct ? draft.key.text : `${Number(draft.key.text) + [1, -1, 2][student % 3]!}`,
      };
    case 'expression':
      return { kind: 'expression', text: ['2*x+1', '1+2*x', 'x+1', '2*x-1', '2*x+1'][student % 5]! };
    case 'none':
      return { kind: 'expression', text: student % 3 === 0 ? 'x+1' : '2*x+1' };
  }
}

type Counts = {
  readonly right: number;
  readonly wrong: number;
  readonly missing: number;
  readonly pending: number;
  readonly late: number;
};
type MutableCounts = { -readonly [Key in keyof Counts]: number };
type ExpectedRun = Counts & {
  readonly number: number;
  readonly label: string;
  readonly questions: readonly (Counts & {
    readonly position: number;
    readonly expected: number;
    readonly submitted: number;
    readonly rate: number | null;
  })[];
  readonly participants: number;
  readonly complete: number;
  readonly partial: number;
  readonly notSubmitted: number;
  readonly unassigned: number;
  readonly submitted: number;
  readonly rate: number | null;
};
const rate = (counts: Counts) => (counts.right + counts.wrong ? counts.right / (counts.right + counts.wrong) : null);
function expectedRun(run: RunPlan, runIndex: number): ExpectedRun {
  const drafts = draftsFor(run);
  const questionCounts = drafts.map((_, question) => ({
    right: 0,
    wrong: 0,
    missing: 0,
    pending: 0,
    late: 0,
    position: question + 1,
    expected: question === run.voided ? 0 : run.participants,
    submitted: 0,
    rate: null as number | null,
  }));
  const students: (Counts & { readonly submitted: number; readonly total: number })[] = [];
  for (let student = 0; student < run.participants; student++) {
    const studentCounts: MutableCounts & { submitted: number; total: number } = {
      right: 0,
      wrong: 0,
      missing: 0,
      pending: 0,
      late: 0,
      submitted: 0,
      total: 0,
    };
    for (let question = 0; question < drafts.length; question++) {
      if (question === run.voided) continue;
      const late = run.late?.student === student && run.late.question === question;
      let state: keyof Counts;
      if (late) state = 'late';
      else if (!submitsOnTime(run, question, student)) state = 'missing';
      else if (drafts[question]!.key.kind === 'none') state = 'pending';
      else state = isCorrect(run, runIndex, question, student) ? 'right' : 'wrong';
      studentCounts[state] += 1;
      questionCounts[question]![state] += 1;
      studentCounts.total += 1;
    }
    studentCounts.submitted = studentCounts.right + studentCounts.wrong + studentCounts.pending + studentCounts.late;
    students.push(studentCounts);
  }
  for (const question of questionCounts) {
    question.submitted = question.expected - question.missing;
    question.rate = rate(question);
  }
  const totals = questionCounts.reduce<Counts>(
    (value, question) => ({
      right: value.right + question.right,
      wrong: value.wrong + question.wrong,
      missing: value.missing + question.missing,
      pending: value.pending + question.pending,
      late: value.late + question.late,
    }),
    { right: 0, wrong: 0, missing: 0, pending: 0, late: 0 },
  );
  return {
    ...totals,
    number: runIndex + 1,
    label: run.label,
    questions: questionCounts,
    participants: run.participants,
    complete: students.filter((student) => student.total > 0 && student.submitted === student.total).length,
    partial: students.filter((student) => student.submitted > 0 && student.submitted < student.total).length,
    notSubmitted: students.filter((student) => student.total > 0 && student.submitted === 0).length,
    unassigned: rosterSize - run.participants,
    submitted: totals.right + totals.wrong + totals.pending + totals.late,
    rate: rate(totals),
  };
}

function assertExercise(actual: Record<string, unknown>, expected: ExpectedRun) {
  const fields = [
    'number',
    'right',
    'wrong',
    'missing',
    'pending',
    'late',
    'participants',
    'complete',
    'partial',
    'notSubmitted',
    'unassigned',
    'submitted',
    'rate',
  ] as const;
  for (const field of fields) {
    if (actual[field] !== expected[field]) {
      throw new Error(
        `第${expected.number}次练习${field}不符：实际=${String(actual[field])}，预期=${String(expected[field])}`,
      );
    }
  }
  const questions = actual['questions'] as readonly Record<string, unknown>[];
  if (questions.length !== expected.questions.length) throw new Error(`第${expected.number}次练习题数不符`);
  for (const [index, question] of expected.questions.entries()) {
    for (const field of [
      'position',
      'right',
      'wrong',
      'missing',
      'pending',
      'late',
      'expected',
      'submitted',
      'rate',
    ] as const) {
      if (questions[index]![field] !== question[field]) {
        throw new Error(
          `第${expected.number}次练习第${index + 1}题${field}不符：实际=${String(questions[index]![field])}，预期=${String(question[field])}`,
        );
      }
    }
  }
}

async function main() {
  const verify = process.env['AICLASS_VISUAL_VERIFY'] === '1';
  const geometry: Record<string, unknown> = {};
  const root = mkdtempSync(join(tmpdir(), 'aiclass-statistics-preview-'));
  const output = resolve(process.argv[2] ?? '../../artifacts/statistics-preview');
  mkdirSync(output, { recursive: true });
  const app = await electron.launch({
    args: ['.', `--user-data-dir=${join(root, 'chrome')}`],
    cwd: resolve(import.meta.dirname, '..'),
    env: {
      ...process.env,
      AICLASS_HEADLESS: verify ? '1' : '0',
      AICLASS_DATA_DIR: join(root, 'hub'),
      AICLASS_HUB_HOST: '127.0.0.1',
      AICLASS_HUB_PORT: '0',
    },
  });
  const sockets: WebSocket[] = [];
  const errors: string[] = [];
  const observe = (page: Page) => {
    page.on('pageerror', (error) => errors.push(String(error)));
    page.on('console', (message) => {
      if (message.type() === 'error') errors.push(message.text());
    });
  };
  for (const page of app.windows()) observe(page);
  app.on('window', observe);
  const pageFor = async (kind: string) => {
    for (let attempt = 0; attempt < 200; attempt++) {
      const page = app
        .windows()
        .find((page) => (kind ? page.url().endsWith(`#${kind}`) : !!page.url() && !page.url().includes('#')));
      if (page) {
        await page.waitForLoadState();
        return page;
      }
      await sleep(50);
    }
    throw new Error(`未打开${kind}窗口`);
  };
  const visual = async (page: Page, name: string, width = 1440, height = 900) => {
    if (!verify) return;
    await app.evaluate(
      ({ BrowserWindow }, { url, width, height }) => {
        const window = BrowserWindow.getAllWindows().find((entry) => entry.webContents.getURL() === url)!;
        window.setBounds({ ...window.getBounds(), width, height });
      },
      { url: page.url(), width, height },
    );
    await page.waitForFunction(({ width, height }) => innerWidth === width && innerHeight === height, {
      width,
      height,
    });
    geometry[name] = await page.evaluate(() => {
      const measured: Record<string, { x: number; y: number; w: number; h: number }> = {};
      for (const selector of [
        '.prepared-question-list',
        '.prepared-preview',
        '.exercise-overview',
        '.exercise-question-table',
        '.exercise-detail',
        '.tools',
        '.collection-layout',
        '.result-layout',
      ]) {
        const node = document.querySelector(selector);
        if (!node) continue;
        const box = node.getBoundingClientRect();
        measured[selector] = {
          x: (box.x / innerWidth) * 100,
          y: (box.y / innerHeight) * 100,
          w: (box.width / innerWidth) * 100,
          h: (box.height / innerHeight) * 100,
        };
      }
      return measured;
    });
    for (const mode of ['light', 'dark'] as const) {
      await page.evaluate((mode) => {
        localStorage.setItem('aiclass.theme.v1', mode);
        window.dispatchEvent(new StorageEvent('storage', { key: 'aiclass.theme.v1', newValue: mode }));
      }, mode);
      await page.waitForFunction(
        (mode) =>
          document.documentElement.classList.contains(mode) &&
          document.getAnimations().every((animation) => animation.playState !== 'running'),
        mode,
      );
      await page.screenshot({ path: join(output, `${name}-${mode}.png`) });
    }
  };
  try {
    const classroom = await pageFor('');
    await state(classroom, (view) => !!view.lesson?.joinLink);
    await command(classroom, {
      c: 'roster.set',
      className: '练习统计演示（虚构学生）',
      text: ['座号 姓名', ...rosterNames.map((name, index) => `${index + 1} ${name}`)].join('\n'),
    });
    const initial = await state(classroom, (view) => view.lesson?.students.length === rosterSize);
    const link = parseJoinLink(initial.lesson!.joinLink!)!;
    const senders: ((frame: Omit<ClientFrame, 'v' | 'id' | 'seq' | 'sentAt'>) => void)[] = [];
    const connectStudent = async (student: number) => {
      if (senders[student]) return;
      const socket = new WebSocket(`wss://127.0.0.1:${initial.hub.port}/classroom/v1`, { rejectUnauthorized: false });
      sockets.push(socket);
      const replies: HubFrame[] = [];
      socket.on('message', (data: Buffer) => replies.push(JSON.parse(data.toString()) as HubFrame));
      await new Promise<void>((done, reject) => {
        socket.once('open', done);
        socket.once('error', reject);
      });
      let seq = 0;
      const send = (frame: Omit<ClientFrame, 'v' | 'id' | 'seq' | 'sentAt'>) =>
        socket.send(
          JSON.stringify({
            ...frame,
            v: 1,
            id: `01JD3Q7Z0000000000000${String(++seq).padStart(5, '0')}`,
            seq,
            sentAt: new Date().toISOString(),
          }),
        );
      senders[student] = send;
      const seat = String(student + 1);
      send({
        type: 'join.request',
        lessonId: link.lessonId,
        body: {
          joinToken: link.joinToken,
          installId: randomUUID(),
          platform: 'ios',
          appVersion: '1.0.0',
          focus: 'none',
          protocols: [1],
          seat,
        },
      });
      const pending = await state(classroom, (view) => !!view.lesson?.pending.some((item) => item.seat === seat));
      await command(classroom, {
        c: 'join.confirm',
        pendingId: pending.lesson!.pending.find((item) => item.seat === seat)!.pendingId,
        accept: true,
      });
      for (let attempt = 0; !replies.some((frame) => frame.type === 'join.accepted'); attempt++) {
        if (attempt > 200) throw new Error(`学生${seat}未加入`);
        await sleep(20);
      }
    };
    const expected = runs.map(expectedRun);
    for (const [runIndex, run] of runs.entries()) {
      for (let student = senders.length; student < run.participants; student++) await connectStudent(student);
      const drafts = draftsFor(run);
      const folderName = `第${runIndex + 1}次 · ${run.label}`;
      await command(classroom, { c: 'prepared.create', name: folderName });
      const created = await state(
        classroom,
        (view) => !!view.preparation?.folders.some((folder) => folder.name === folderName),
      );
      const folder = created.preparation!.folders.find((entry) => entry.name === folderName)!;
      await command(classroom, {
        c: 'prepared.save',
        folderId: folder.id,
        revision: folder.revision,
        value: { drafts, allowChange: true, timerSeconds: null },
      });
      await state(
        classroom,
        (view) => view.preparation?.folders.find((entry) => entry.id === folder.id)?.count === drafts.length,
      );
      const itemCount = (await classroom.evaluate(() => window.board.getView())).lesson?.items.length ?? 0;
      await command(classroom, { c: 'prepared.publish', folderId: folder.id });
      const issuedView = await state(classroom, (view) => view.lesson?.items.length === itemCount + drafts.length);
      const issued = issuedView.lesson!.items.slice(itemCount);
      const initial = drafts.map(
        (_, question) =>
          Array.from({ length: run.participants }, (_, student) => student).filter((student) =>
            submitsOnTime(run, question, student),
          ).length,
      );
      for (let student = 0; student < run.participants; student++) {
        for (const [question, draft] of drafts.entries()) {
          if (!submitsOnTime(run, question, student)) continue;
          senders[student]!({
            type: 'answer.submit',
            lessonId: link.lessonId,
            body: {
              itemId: issued[question]!.itemId,
              submissionId: randomUUID(),
              answer: answerFor(draft, isCorrect(run, runIndex, question, student), student),
              elapsedMs: 16000 + runIndex * 7000 + student * 1730 + question * 9200,
              createdOffline: false,
            },
          });
        }
      }
      await state(classroom, (view) =>
        issued.every((item, question) =>
          view.lesson?.items.some((entry) => entry.itemId === item.itemId && entry.submitted === initial[question]),
        ),
      );
      await command(classroom, { c: 'items.close' });
      if (run.late) {
        senders[run.late.student]!({
          type: 'answer.submit',
          lessonId: link.lessonId,
          body: {
            itemId: issued[run.late.question]!.itemId,
            submissionId: randomUUID(),
            answer: answerFor(
              drafts[run.late.question]!,
              isCorrect(run, runIndex, run.late.question, run.late.student),
              run.late.student,
            ),
            elapsedMs: 52000,
            createdOffline: true,
          },
        });
        await state(
          classroom,
          (view) =>
            !!view.lesson?.items.some(
              (entry) =>
                entry.itemId === issued[run.late!.question]!.itemId &&
                entry.submitted === initial[run.late!.question]! + 1,
            ),
        );
      }
      if (run.voided !== undefined)
        await command(classroom, {
          c: 'item.void',
          itemId: issued[run.voided]!.itemId,
          reason: 'wrong_item',
        });
      for (const [question, item] of issued.entries())
        if (question !== run.voided) await command(classroom, { c: 'item.reveal', itemId: item.itemId, countLate: [] });
    }
    await visual(classroom, 'classroom');
    if (verify) {
      await command(classroom, { c: 'window.open', kind: 'prepared' });
      const prepared = await pageFor('prepared');
      await prepared.locator('.prepared-stem .math-formula').first().waitFor();
      await visual(prepared, 'preparation');
    }
    const report = await classroom.evaluate(() => window.board.report());
    const exercises = report?.exercises;
    if (!exercises || exercises.length !== runs.length)
      throw new Error(`演示练习数不符：实际=${exercises?.length ?? 0}，预期=${runs.length}`);
    for (const [index, exercise] of exercises.entries())
      assertExercise(exercise as unknown as Record<string, unknown>, expected[index]!);
    const exercise = exercises.at(-1)!;
    await command(classroom, { c: 'window.open', kind: 'practice' });
    const practice = await pageFor('practice');
    await command(practice, { c: 'window.mode', mode: 'full' });
    await practice.getByRole('button', { name: '练习统计', exact: true }).click();
    const stats = practice.getByRole('dialog', { name: '练习统计', exact: true });
    await stats.getByRole('meter', { name: '已判定作答正确率' }).waitFor();
    const pickerButton = stats.getByRole('button', { name: /^第 \d+ 次练习 · \d+ 题$/ });
    await pickerButton.click();
    const runPicker = practice.locator('[aria-label="选择练习"]');
    await runPicker.waitFor();
    await practice.screenshot({ path: join(output, 'run-picker.png') });
    await visual(practice, 'run-picker');
    for (const run of expected) {
      if (!(await runPicker.isVisible())) await pickerButton.click();
      await runPicker.waitFor({ state: 'visible' });
      await runPicker
        .getByRole('button', { name: `第 ${run.number} 次 · ${run.questions.length} 题`, exact: true })
        .click();
      await runPicker.waitFor({ state: 'hidden' });
      await stats.getByText(`第 ${run.number} 次练习`, { exact: true }).waitFor();
      const name = run.number === expected.length ? 'overview' : `run-${run.number}-overview`;
      await practice.screenshot({ path: join(output, `${name}.png`) });
      await visual(practice, name);
    }
    await stats.getByRole('tab', { name: '按学生', exact: true }).click();
    await practice.screenshot({ path: join(output, 'students.png') });
    await stats.getByRole('tab', { name: '按知识点', exact: true }).click();
    await practice.screenshot({ path: join(output, 'knowledge.png') });
    await stats.getByRole('tab', { name: '按题目', exact: true }).click();
    const reviewQuestion = exercise.questions
      .filter((question) => question.wrong > 0)
      .sort((a, b) => b.wrong - a.wrong)[0];
    if (!reviewQuestion) throw new Error('综合巩固缺少可演示的错题');
    const reviewLabel = `第 ${reviewQuestion.position} 题`;
    await stats.getByRole('button', { name: reviewLabel, exact: true }).click();
    await stats.getByRole('tab', { name: '答错', exact: true }).click();
    await stats.locator('.exercise-response-row').first().waitFor();
    if (!verify)
      await app.evaluate(({ BrowserWindow }) => {
        const window = BrowserWindow.getAllWindows().find((window) =>
          window.webContents.getURL().endsWith('#practice'),
        )!;
        window.setTitle('AIClass · 练习统计演示');
        window.show();
        window.focus();
      });
    await practice.screenshot({ path: join(output, 'question-detail.png') });
    await visual(practice, 'question-detail');
    if (verify) {
      await stats.getByRole('button', { name: `讲评${reviewLabel}`, exact: true }).click();
      await stats.waitFor({ state: 'hidden' });
      await practice.getByRole('table', { name: '作答分布', exact: true }).waitFor();
      await visual(practice, 'review');
      await visual(practice, 'review-short', 900, 480);
      await visual(practice, 'review-narrow', 480, 740);
    }
    if (errors.length) throw new Error(errors.join('\n'));
    writeFileSync(
      join(output, 'preview.json'),
      JSON.stringify(
        {
          fictional: true,
          dataDir: root,
          lessonId: link.lessonId,
          exerciseId: exercise.id,
          roster: rosterSize,
          latest: expected.at(-1),
          runs: exercises.map((entry, index) => ({
            id: entry.id,
            label: expected[index]!.label,
            participants: entry.participants,
            questions: entry.questions.length,
            submitted: entry.submitted,
            right: entry.right,
            wrong: entry.wrong,
            pending: entry.pending,
            missing: entry.missing,
            late: entry.late,
            rate: entry.rate,
            complete: entry.complete,
            partial: entry.partial,
            notSubmitted: entry.notSubmitted,
            unassigned: entry.unassigned,
          })),
        },
        null,
        2,
      ) + '\n',
    );
    console.log(
      `READY ${output}; ${runs.length}次练习/${rosterSize}人名册，最新${exercise.participants}人参与/${exercise.questions.length}题，${exercise.submitted}份提交，正确率${Math.round((exercise.rate ?? 0) * 100)}%；数据目录${root}`,
    );
    for (const socket of sockets) socket.close();
    if (verify) {
      writeFileSync(join(output, 'geometry.json'), JSON.stringify(geometry, null, 2));
      await app.close();
      return;
    }
    await new Promise<void>((done) => app.process().once('exit', () => done()));
  } catch (error) {
    for (const socket of sockets) socket.close();
    await app.close();
    throw error;
  }
}
void main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
