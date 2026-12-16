import { mkdtempSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import fc from 'fast-check';
import { afterEach, describe, expect, it } from 'vitest';
import { plainSecretBox } from '../scripts/plain-secret-box';
import { PreparedStore, parsePreparedFolder } from '../src/main/board/prepared-store';
import { RollingLogger, redactSecrets } from '../src/main/diagnostics';
import { buildReportCsv, reportCsvFilename } from '../src/renderer/src/features/practice/report-export';
import type { Question, Status, Student } from '../src/renderer/src/features/practice/types';
import { DEFAULT_TOOLS, parseToolOrder } from '../src/renderer/src/toolbar/tools';
import { captureEditorAnchor, capturePixels } from '../src/shared/capture';
import { parseCommand } from '../src/shared/commands';
import { defaultDailyPracticeName, folderModule, type PracticeModule, type PreparedSet } from '../src/shared/prepared';

const tempDirs: string[] = [];
function tempDir(prefix: string): string {
  const dir = mkdtempSync(join(tmpdir(), prefix));
  tempDirs.push(dir);
  return dir;
}

afterEach(() => {
  for (const dir of tempDirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function parseCsvRows(text: string): string[][] {
  const body = text.startsWith('\uFEFF') ? text.slice(1) : text;
  const rows: string[][] = [];
  let row: string[] = [];
  let cell = '';
  let inQuotes = false;
  for (let i = 0; i < body.length; i++) {
    const ch = body[i]!;
    if (inQuotes) {
      if (ch === '"' && body[i + 1] === '"') {
        cell += '"';
        i++;
      } else if (ch === '"') {
        inQuotes = false;
      } else {
        cell += ch;
      }
    } else if (ch === '"') {
      inQuotes = true;
    } else if (ch === ',') {
      row.push(cell);
      cell = '';
    } else if (ch === '\r' && body[i + 1] === '\n') {
      row.push(cell);
      rows.push(row);
      row = [];
      cell = '';
      i++;
    } else {
      cell += ch;
    }
  }
  if (cell.length > 0 || row.length > 0) {
    row.push(cell);
    rows.push(row);
  }
  return rows;
}

const sampleSet: PreparedSet = {
  allowChange: true,
  timerSeconds: 45,
  drafts: [
    {
      kind: 'choice',
      source: 'screenshot',
      problemId: 'p-1',
      problemType: 'choice',
      stem: '',
      options: [
        { key: 'a', text: '' },
        { key: 'b', text: '' },
      ],
      figureUrls: [],
      kp: [],
      difficulty: 2,
      aiGenerated: false,
      key: { kind: 'choice', option: 'a', answerLabel: 'A', keyStatus: 'teacher_confirmed' },
    },
  ],
};

describe('formal invariants and bug-regression property tests', () => {
  it('PreparedStore preserves referential integrity, newest-first order, and module isolation under arbitrary op sequences', async () => {
    const opArb = fc.oneof(
      fc.record({
        op: fc.constant('create' as const),
        name: fc.string({ minLength: 1, maxLength: 30 }).filter((s) => s.trim().length > 0),
        module: fc.constantFrom<PracticeModule>('quiz', 'interactive'),
        subject: fc.constantFrom('数学', '语文', '英语', '物理', '化学'),
      }),
      fc.record({
        op: fc.constant('select' as const),
        idx: fc.nat(20),
      }),
      fc.record({
        op: fc.constant('rename' as const),
        idx: fc.nat(20),
        name: fc.string({ minLength: 1, maxLength: 30 }).filter((s) => s.trim().length > 0),
      }),
      fc.record({
        op: fc.constant('save' as const),
        idx: fc.nat(20),
      }),
      fc.record({
        op: fc.constant('delete' as const),
        idx: fc.nat(20),
      }),
    );

    await fc.assert(
      fc.asyncProperty(fc.array(opArb, { minLength: 1, maxLength: 18 }), async (ops) => {
        const dir = tempDir('prop-prepared-');
        const store = await PreparedStore.open(dir, plainSecretBox);
        const expectedModule = new Map<string, PracticeModule>();
        expectedModule.set(store.active.id, folderModule(store.active));

        for (const step of ops) {
          const folders = store.index.folders;
          if (step.op === 'create') {
            await store.create(step.name, { module: step.module, subject: step.subject });
            expectedModule.set(store.active.id, step.module);
          } else {
            const pick = folders[step.idx % folders.length]!;
            if (step.op === 'select') {
              await store.select(pick.id);
            } else if (step.op === 'rename') {
              await store.rename(pick.id, step.name);
            } else if (step.op === 'save') {
              await store.save(sampleSet, pick.id);
            } else {
              await store.delete(pick.id);
              expectedModule.delete(pick.id);
              if (!expectedModule.has(store.active.id)) {
                expectedModule.set(store.active.id, folderModule(store.active));
              }
            }
          }

          const idx = store.index;
          expect(idx.folders.length).toBeGreaterThanOrEqual(1);
          expect(idx.folders.length).toBeLessThanOrEqual(100);
          expect(idx.folders.some((f) => f.id === idx.activeId)).toBe(true);
          expect(new Set(idx.folders.map((f) => f.id)).size).toBe(idx.folders.length);
          for (let i = 1; i < idx.folders.length; i++) {
            expect(idx.folders[i - 1]!.updatedAt).toBeGreaterThanOrEqual(idx.folders[i]!.updatedAt);
          }
          for (const f of idx.folders) {
            const expected = expectedModule.get(f.id);
            if (expected !== undefined) expect(folderModule(f)).toBe(expected);
            expect(parsePreparedFolder(store.folder(f.id))).toBeDefined();
          }
        }
      }),
      { numRuns: 25 },
    );
  });

  it('defaultDailyPracticeName always satisfies PreparedStore name length <= 80 and non-empty invariant', () => {
    fc.assert(
      fc.property(
        fc.constantFrom<PracticeModule>('quiz', 'interactive'),
        fc.oneof(fc.string({ minLength: 0, maxLength: 30 }), fc.string({ minLength: 60, maxLength: 100 })),
        fc.date({ min: new Date(2000, 0, 1), max: new Date(2099, 11, 31), noInvalidDate: true }),
        (mod, subject, date) => {
          const name = defaultDailyPracticeName(mod, subject, date);
          expect(name.trim().length).toBeGreaterThan(0);
          expect(name.length).toBeLessThanOrEqual(80);
          expect(parseCommand({ c: 'prepared.create', name, module: mod })).toBeDefined();
        },
      ),
      { numRuns: 200 },
    );
  });

  it('captureEditorAnchor always stays geometrically within viewport bounds for all selections and DPIs', () => {
    fc.assert(
      fc.property(
        fc.option(
          fc
            .record({
              x: fc.double({ min: 0, max: 95, noNaN: true }),
              y: fc.double({ min: 0, max: 95, noNaN: true }),
              w: fc.double({ min: 2, max: 100, noNaN: true }),
              h: fc.double({ min: 2, max: 100, noNaN: true }),
            })
            .map(({ x, y, w, h }) => ({
              x,
              y,
              width: Math.min(w, 100 - x),
              height: Math.min(h, 100 - y),
            })),
          { nil: null },
        ),
        fc.integer({ min: 800, max: 3840 }),
        fc.integer({ min: 600, max: 2160 }),
        fc.double({ min: 0.75, max: 2.5, noNaN: true }),
        (selection, viewportW, viewportH, mm) => {
          const anchor = captureEditorAnchor(selection, viewportW, viewportH, mm);
          expect(anchor.left).toBeGreaterThanOrEqual(0);
          expect(anchor.left + anchor.width).toBeLessThanOrEqual(viewportW);
          expect(anchor.maxHeight).toBeGreaterThan(0);
          expect(anchor.maxHeight).toBeLessThanOrEqual(viewportH);
          const hasTop = anchor.top !== undefined;
          const hasBottom = anchor.bottom !== undefined;
          expect(hasTop !== hasBottom).toBe(true);
          if (anchor.top !== undefined) {
            expect(anchor.top).toBeGreaterThanOrEqual(0);
            expect(anchor.top + anchor.maxHeight).toBeLessThanOrEqual(viewportH);
          }
          if (anchor.bottom !== undefined) {
            expect(anchor.bottom).toBeGreaterThanOrEqual(0);
            expect(anchor.bottom + anchor.maxHeight).toBeLessThanOrEqual(viewportH);
          }
        },
      ),
      { numRuns: 400 },
    );
  });

  it('capturePixels never produces out-of-bounds pixels or sub-8px degenerate crops', () => {
    fc.assert(
      fc.property(
        fc.anything(),
        fc.integer({ min: 16, max: 3840 }),
        fc.integer({ min: 16, max: 2160 }),
        (raw, width, height) => {
          const rect = capturePixels(raw, width, height);
          if (rect === undefined) return;
          expect(rect.x).toBeGreaterThanOrEqual(0);
          expect(rect.y).toBeGreaterThanOrEqual(0);
          expect(rect.width).toBeGreaterThanOrEqual(8);
          expect(rect.height).toBeGreaterThanOrEqual(8);
          expect(rect.x + rect.width).toBeLessThanOrEqual(width);
          expect(rect.y + rect.height).toBeLessThanOrEqual(height);
        },
      ),
      { numRuns: 300 },
    );
  });

  it('parseCommand never throws on arbitrary IPC payloads and enforces all schema invariants', () => {
    fc.assert(
      fc.property(fc.anything(), (payload) => {
        const parsed = parseCommand(payload);
        if (!parsed) return;
        if (parsed.c === 'prepared.create') {
          expect(parsed.name.trim().length).toBeGreaterThan(0);
          expect(parsed.name.length).toBeLessThanOrEqual(80);
          if (parsed.module !== undefined) expect(['quiz', 'interactive']).toContain(parsed.module);
          if (parsed.subject !== undefined) expect(parsed.subject.length).toBeLessThanOrEqual(32);
        }
        if (parsed.c === 'prepared.select' || parsed.c === 'prepared.delete') {
          expect(parsed.folderId.length).toBeGreaterThan(0);
          expect(parsed.folderId.length).toBeLessThanOrEqual(64);
        }
      }),
      { numRuns: 500 },
    );
  });

  it('buildReportCsv preserves column alignment, prevents formula injection, and produces safe filenames', () => {
    const statusArb = fc.constantFrom<Status>('correct', 'partial', 'wrong', 'blank', 'pending');
    fc.assert(
      fc.property(
        fc.string({ minLength: 0, maxLength: 60 }),
        fc.array(fc.string({ minLength: 1, maxLength: 15 }), { minLength: 1, maxLength: 6 }),
        fc.array(
          fc.record({
            seat: fc.string({ minLength: 1, maxLength: 6 }),
            name: fc.string({ minLength: 1, maxLength: 25 }),
            results: fc.array(statusArb, { minLength: 6, maxLength: 6 }),
          }),
          { minLength: 0, maxLength: 12 },
        ),
        (title, qTypes, rawStudents) => {
          const questions: Question[] = qTypes.map((type, index) => ({
            originalIndex: index,
            no: index + 1,
            ai: false,
            type,
            stem: '',
            choices: [],
            answer: '',
            analysis: [],
            difficulty: '',
            knowledge: '',
          }));
          const students: Student[] = rawStudents.map((s) => ({
            seat: s.seat,
            name: s.name,
            group: 1,
            seconds: 10,
            results: s.results.slice(0, questions.length),
            finalResults: s.results.slice(0, questions.length),
          }));
          const csv = buildReportCsv({ title, questions, students });
          expect(csv.startsWith('\uFEFF')).toBe(true);
          const rows = parseCsvRows(csv);
          expect(rows.length).toBe(1 + students.length);
          for (const row of rows) {
            expect(row.length).toBe(6 + questions.length);
            for (const cell of row) {
              expect(/^[=+\-@\t\r]/.test(cell)).toBe(false);
            }
          }
          const filename = reportCsvFilename(title);
          expect(filename.endsWith('.csv')).toBe(true);
          expect(/[\\/:*?"<>|]/.test(filename)).toBe(false);
        },
      ),
      { numRuns: 150 },
    );
  });

  it('redactSecrets never leaks bearer or JSON tokens and RollingLogger bounds file count', () => {
    const tokenArb = fc.stringMatching(/^[A-Za-z0-9_-]{16,48}$/);
    fc.assert(
      fc.property(tokenArb, (secret) => {
        const samples = [
          `Authorization: Bearer ${secret}`,
          JSON.stringify({ token: secret, classroomToken: secret, gatewayToken: secret }),
          `https://example.com/cb?token=${secret}&ok=1`,
        ];
        for (const raw of samples) {
          expect(redactSecrets(raw)).not.toContain(secret);
        }
      }),
      { numRuns: 200 },
    );

    const dir = tempDir('prop-log-');
    const logger = new RollingLogger(dir, { maxBytes: 120, maxFiles: 3 });
    for (let i = 0; i < 20; i++) logger.log('info', `evt-${i}`, { n: i, pad: 'a'.repeat(60) });
    expect(readdirSync(dir).length).toBeLessThanOrEqual(4);
  });

  it('parseToolOrder always returns a complete duplicate-free permutation of DEFAULT_TOOLS on arbitrary input', () => {
    const expectedIds = new Set<string>(DEFAULT_TOOLS.map((t) => t.id));
    fc.assert(
      fc.property(fc.anything(), (raw) => {
        const result = parseToolOrder(raw);
        expect(result.length).toBe(DEFAULT_TOOLS.length);
        const ids = new Set<string>(result.map((t) => t.id));
        expect(ids).toEqual(expectedIds);
      }),
      { numRuns: 300 },
    );
  });
});
