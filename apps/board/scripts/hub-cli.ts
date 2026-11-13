// 命令行跑中枢（不需要 Electron）：压测和学生端联调用。名册是 1..N 号，加入自动确认（--auto-confirm）。
// 用法：npx tsx scripts/hub-cli.ts --students 56 --rounds 3 --auto-confirm --link-file /tmp/link
// 输出：一行 JOIN_LINK=…，最后一行 STATS={…}（中枢这边看到的收齐时间、抢答结果）。
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { parseArgs } from 'node:util';
import { ProtocolValidator } from '../src/main/hub/protocol-validator';
import { HubService } from '../src/main/hub/service';
import { plainSecretBox } from '../src/main/hub/store/secure-file';

const { values } = parseArgs({
  options: {
    students: { type: 'string', default: '56' },
    rounds: { type: 'string', default: '3' },
    port: { type: 'string', default: '47321' },
    host: { type: 'string', default: '0.0.0.0' },
    address: { type: 'string' },
    data: { type: 'string' },
    'auto-confirm': { type: 'boolean', default: false },
    'link-file': { type: 'string' },
    'join-timeout': { type: 'string', default: '60' },
  },
});

const students = Number(values.students);
const rounds = Number(values.rounds);
const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

async function waitFor(condition: () => boolean, timeoutMs: number): Promise<boolean> {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    if (condition()) return true;
    await sleep(20);
  }
  return condition();
}

function percentile(values: number[], p: number): number {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1)]!;
}

async function main(): Promise<void> {
  let hub: HubService | undefined = undefined;
  hub = await HubService.start({
    paths: { root: values.data ?? mkdtempSync(join(tmpdir(), 'aiclass-hub-cli-')) },
    box: plainSecretBox,
    validator: new ProtocolValidator(),
    port: Number(values.port),
    host: values.host,
    ...(values.address === undefined ? {} : { addresses: () => [values.address!] }),
    selfCheck: true,
    onChange: () => {
      if (!values['auto-confirm'] || hub === undefined) return;
      for (const pending of hub.pendingJoins()) hub.confirmJoin(pending.pendingId, true);
    },
  });
  hub.setRoster({
    className: '压测班',
    students: Array.from({ length: students }, (_, i) => ({ seat: String(i + 1), name: `学生${i + 1}` })),
  });
  const started = hub.startLesson('压测');
  if (!started.ok) throw new Error(started.error);
  const link = hub.joinLink()!;
  console.log(`JOIN_LINK=${link}`);
  if (values['link-file'] !== undefined) writeFileSync(values['link-file'], link);

  const joined = () => [...hub.lesson!.students.keys()].filter((ref) => hub.isConnected(ref)).length;
  await waitFor(() => joined() >= students, Number(values['join-timeout']) * 1000);
  console.log(`JOINED=${joined()}`);

  const collectMs: number[] = [];
  const buzzOutcomes: string[] = [];
  for (let round = 1; round <= rounds; round += 1) {
    const result = hub.openItems(
      [
        {
          item: {
            kind: 'choice',
            source: 'teacher',
            problem: {
              id: `load-${round}`,
              type: 'choice',
              stem: `压测第 ${round} 题`,
              options: [
                { key: 'a', text: '甲' },
                { key: 'b', text: '乙' },
                { key: 'c', text: '丙' },
              ],
              figures: [],
            },
            kp: [],
            difficulty: 1,
            aiGenerated: false,
          },
          key: { kind: 'choice', option: 'b', answerLabel: 'B. 乙', keyStatus: 'teacher_confirmed' },
        },
      ],
      { allowChange: false, timerMs: 30_000 },
    );
    if (!result.ok) throw new Error(result.error);
    const opened = Date.now();
    const item = hub.lesson!.openItemList()[0]!;
    await waitFor(() => item.submissions.size >= joined(), 20_000);
    collectMs.push(Date.now() - opened);
    hub.closeItems();
    await hub.reveal(item.itemId);
    await sleep(500);

    const buzz = hub.openBuzz(false);
    if (!buzz.ok) throw new Error(buzz.error);
    const current = hub.lesson!.activeBuzz()!;
    await waitFor(() => current.outcome !== undefined, 15_000);
    buzzOutcomes.push(current.outcome ?? 'timeout');
    await sleep(300);
  }
  hub.endLesson();
  await sleep(300);
  const stats = {
    students,
    joined: hub.lesson!.students.size,
    rounds,
    collectAllMsP50: percentile(collectMs, 50),
    collectAllMsMax: Math.max(...collectMs),
    submissions: [...hub.lesson!.items.values()].map((item) => item.submissions.size),
    buzzOutcomes,
  };
  console.log(`STATS=${JSON.stringify(stats)}`);
  await hub.close();
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
