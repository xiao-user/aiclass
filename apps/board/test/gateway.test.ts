import oldArchive from './fixtures/legacy-exercise-archive.json';
import { describe, expect, it } from 'vitest';
import { draftFromBank, prepareBankItems } from '../src/main/gateway/bank';
import { GatewayClient, normalizeGatewayUrl, type BankKey, type BankProblem } from '../src/main/gateway/client';
import { parseCommand } from '../src/shared/commands';
import { parseBankQuery } from '../src/shared/ipc-contract';

const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0]);

function fakeFetch(routes: Record<string, () => Response>, seen: { url: string; init?: RequestInit }[] = []) {
  return (url: string, init?: RequestInit): Promise<Response> => {
    seen.push({ url, ...(init === undefined ? {} : { init }) });
    const path = new URL(url).pathname;
    const route = routes[`${init?.method ?? 'GET'} ${path}`];
    return route === undefined ? Promise.resolve(new Response('no', { status: 404 })) : Promise.resolve(route());
  };
}

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), { status });

const problem: BankProblem = {
  id: 'cmm-718',
  type: 'choice',
  stem: 'CE 的长是',
  options: [
    { key: 'a', text: '$2$' },
    { key: 'b', text: '$4$' },
  ],
  figures: [{ url: '/v1/problems/figures/718.png' }],
  kp: ['m9a-circle', 'not a kp'],
};
const key: BankKey = {
  problemId: 'cmm-718',
  kind: 'choice',
  option: 'b',
  answerLabel: 'B. $4$',
  solution: '故选 B.',
  answerStatus: 'corroborated',
};

describe('网关地址', () => {
  it('只认 http / https，去掉末尾斜杠；带账号密码、查询串的不认', () => {
    expect(normalizeGatewayUrl(' http://localhost:8787/ ')).toBe('http://localhost:8787');
    expect(normalizeGatewayUrl('https://api.example.com')).toBe('https://api.example.com');
    expect(normalizeGatewayUrl('file:///etc/passwd')).toBeUndefined();
    expect(normalizeGatewayUrl('javascript:alert(1)')).toBeUndefined();
    expect(normalizeGatewayUrl('https://user:pw@api.example.com')).toBeUndefined();
    expect(normalizeGatewayUrl('https://api.example.com/?token=x')).toBeUndefined();
    expect(normalizeGatewayUrl('不是地址')).toBeUndefined();
  });

  it('命令和题库查询先过形状检查', () => {
    expect(parseCommand({ c: 'gateway.set', url: 'http://localhost:8787', token: '' })).toBeDefined();
    expect(parseCommand({ c: 'gateway.set', url: 'x'.repeat(201), token: '' })).toBeUndefined();
    expect(parseBankQuery({ q: 'list', kp: 'm9a-circle', type: 'choice', offset: 0 })).toBeDefined();
    expect(parseBankQuery({ q: 'list', kp: 'm9a-circle', type: 'essay', offset: 0 })).toBeUndefined();
    expect(parseBankQuery({ q: 'prepare', ids: Array(9).fill('cmm-1') })).toBeUndefined();
    expect(parseBankQuery({ q: 'shell' })).toBeUndefined();
  });
});

describe('GatewayClient', () => {
  it('令牌放在请求头；按题号取题、取答案键', async () => {
    const seen: { url: string; init?: RequestInit }[] = [];
    const client = new GatewayClient(
      { url: 'http://localhost:8787', token: 'tok-board' },
      fakeFetch(
        {
          'POST /v1/practice/problems': () => json({ problems: [{ ...problem, knowledgePointIds: problem.kp }] }),
          'POST /v1/classroom/keys': () => json({ keys: [key], missing: ['cmm-0'] }),
        },
        seen,
      ),
    );
    expect((await client.problemsById(['cmm-718']))[0]?.id).toBe('cmm-718');
    expect(await client.keys(['cmm-718', 'cmm-0'])).toEqual({ keys: [key], missing: ['cmm-0'] });
    expect(new Headers(seen[0]?.init?.headers).get('authorization')).toBe('Bearer tok-board');
  });

  it('网关的错误变成一句话；形状不对的条目丢掉', async () => {
    const client = new GatewayClient(
      { url: 'http://localhost:8787', token: 'tok-student' },
      fakeFetch({
        'POST /v1/classroom/keys': () => json({ error: { code: 'forbidden' } }, 403),
        'GET /v1/practice/kps': () => json({ kps: [{ kp: 'm9a-circle', choice: 3, fill: 1 }, { kp: 42 }, 'junk'] }),
      }),
    );
    await expect(client.keys(['cmm-718'])).rejects.toThrow('不是大屏令牌');
    expect(await client.kps()).toEqual([{ kp: 'm9a-circle', choice: 3, fill: 1 }]);
    const offline = new GatewayClient({ url: 'http://localhost:1', token: '' }, () =>
      Promise.reject(new Error('ECONNREFUSED')),
    );
    await expect(offline.kps()).rejects.toThrow('连不上网关');
  });

  it('配图只取网关自己的地址', async () => {
    const client = new GatewayClient(
      { url: 'http://localhost:8787', token: '' },
      fakeFetch({ 'GET /v1/problems/figures/718.png': () => new Response(PNG) }),
    );
    expect(await client.file('/v1/problems/figures/718.png')).toEqual(PNG);
    await expect(client.file('http://evil.example.com/x.png')).rejects.toThrow('不在网关上');
  });
});

it('opens a legacy archive and checks nested history data before rendering', async () => {
  const { lessonId, exercises, items } = oldArchive;
  const path = `/v1/classroom/archives/${lessonId}`;
  let response: unknown = { lessonId, exercises, items };
  const client = new GatewayClient(
    { url: 'http://localhost:8787', token: '' },
    fakeFetch({ [`GET ${path}`]: () => json(response) }),
  );

  for (const version of [{}, { schemaVersion: 1 }]) {
    response = { lessonId, exercises, items, ...version };
    const report = await client.archivedLesson(lessonId);
    expect(report.exercises[0]?.students[0]?.responses[0]).toMatchObject({ state: 'right', answer: 'B' });
    expect(report.items[0]?.figureUrls).toEqual(oldArchive.figures);
  }
  response = { lessonId, exercises, items: [{ ...items[0], figureUrls: [12] }] };
  await expect(client.archivedLesson(lessonId)).rejects.toThrow('练习历史格式无效');
  response = { lessonId, exercises, items, schemaVersion: 2 };
  await expect(client.archivedLesson(lessonId)).rejects.toThrow('练习历史格式无效');
});

describe('题库题 → 发题草稿', () => {
  it('选择题带答案键和配图；没印证的答案当"未确认"', () => {
    const draft = draftFromBank(problem, key, ['/files/a.png'])!;
    expect(draft).toMatchObject({
      kind: 'choice',
      source: 'bank',
      problemId: 'cmm-718',
      kp: ['m9a-circle'],
      key: { kind: 'choice', option: 'b', answerLabel: 'B. $4$', keyStatus: 'corroborated' },
      solution: '故选 B.',
    });
    expect(draftFromBank(problem, { ...key, answerStatus: 'reference' }, [])?.key.keyStatus).toBe('unconfirmed');
  });

  it('填空题按答案的写法分数值 / 式子；题型和答案对不上的不发', () => {
    const fill: BankProblem = { ...problem, type: 'fill', options: [] };
    const number: BankKey = {
      problemId: 'cmm-718',
      kind: 'number',
      text: '4',
      answerLabel: '$4$',
      answerStatus: 'reference',
    };
    expect(draftFromBank(fill, number, [])?.kind).toBe('number');
    expect(draftFromBank(fill, key, [])).toBeUndefined();
    expect(draftFromBank(problem, { ...key, option: 'e' }, [])).toBeUndefined();
  });

  it('超长的选项截断，不让整道题发不出去', () => {
    const long = { ...problem, options: [{ key: 'a', text: 'x'.repeat(600) }, problem.options[1]!] };
    const draft = draftFromBank(long, key, [])!;
    expect(draft.options[0]!.text).toHaveLength(500);
    expect(parseCommand({ c: 'items.open', drafts: [draft], allowChange: true, timerSeconds: null })).toBeDefined();
  });

  it('按题号准备：配图存进中枢，缺题、缺答案的列在 failed', async () => {
    const stored: string[] = [];
    const client = new GatewayClient(
      { url: 'http://localhost:8787', token: '' },
      fakeFetch({
        'POST /v1/practice/problems': () => json({ problems: [{ ...problem, knowledgePointIds: problem.kp }] }),
        'POST /v1/classroom/keys': () => json({ keys: [key], missing: ['cmm-9'] }),
        'GET /v1/problems/figures/718.png': () => new Response(PNG),
      }),
    );
    const prepared = await prepareBankItems(client, ['cmm-718', 'cmm-9'], (_bytes, extension) => {
      stored.push(extension);
      return `/files/${'a'.repeat(64)}.${extension}`;
    });
    expect(stored).toEqual(['png']);
    expect(prepared.failed).toEqual(['cmm-9']);
    expect(prepared.drafts[0]?.figureUrls).toEqual([`/files/${'a'.repeat(64)}.png`]);
  });
});
