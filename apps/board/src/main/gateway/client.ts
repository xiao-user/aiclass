// 大屏端调 AI 网关：课前取题（ai-protocol.md 4.11，不含答案）、取答案键（4.14，只认大屏令牌）、取题目配图。
// 只在主进程里用；界面不联网（内容安全策略 connect-src 'none'）。网关的回复也当半可信数据：形状不对的条目丢掉。

export interface GatewaySettings {
  /** 网关地址，例如 http://localhost:8787 或 https://api.example.com */
  readonly url: string;
  /** 大屏令牌（AUTH_BOARD_TOKENS 里的）；网关是开发模式时可以空着。 */
  readonly token: string;
}

export interface BankKp {
  readonly kp: string;
  readonly choice: number;
  readonly fill: number;
}

export interface BankProblem {
  readonly id: string;
  readonly type: 'choice' | 'fill' | 'solve';
  readonly stem: string;
  readonly options: readonly { readonly key: string; readonly text: string }[];
  readonly figures: readonly { readonly url: string }[];
  readonly kp: readonly string[];
}

export interface BankKey {
  readonly problemId: string;
  readonly kind: 'choice' | 'number' | 'expression';
  readonly option?: string;
  readonly text?: string;
  readonly answerLabel: string;
  readonly solution?: string;
  /** corroborated：数据集的解析印证了；verified：网关核验过；reference：没法印证，要老师确认 */
  readonly answerStatus: 'corroborated' | 'verified' | 'reference';
}

export class GatewayError extends Error {
  readonly status: number | undefined;

  constructor(message: string, status?: number) {
    super(message);
    this.status = status;
  }
}

type Fetch = (input: string, init?: RequestInit) => Promise<Response>;

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const str = (value: unknown, max = 8000): string | undefined =>
  typeof value === 'string' && value.length <= max ? value : undefined;
const num = (value: unknown): number => (typeof value === 'number' && Number.isFinite(value) ? value : 0);

/** 网关地址只认 http / https，去掉末尾的斜杠；不合法返回 undefined。 */
export function normalizeGatewayUrl(raw: string): string | undefined {
  try {
    const url = new URL(raw.trim());
    if (url.protocol !== 'http:' && url.protocol !== 'https:') return undefined;
    if (url.username !== '' || url.password !== '' || url.search !== '' || url.hash !== '') return undefined;
    return url.toString().replace(/\/+$/, '');
  } catch {
    return undefined;
  }
}

function parseProblem(value: unknown): BankProblem | undefined {
  if (!isRecord(value)) return undefined;
  const id = str(value['id'], 64);
  const type = value['type'];
  const stem = str(value['stem']);
  if (id === undefined || stem === undefined || (type !== 'choice' && type !== 'fill' && type !== 'solve')) {
    return undefined;
  }
  const options = (Array.isArray(value['options']) ? value['options'] : []).flatMap((option) => {
    const key = isRecord(option) ? str(option['key'], 1) : undefined;
    const text = isRecord(option) ? str(option['text']) : undefined;
    return key !== undefined && text !== undefined ? [{ key: key.toLowerCase(), text }] : [];
  });
  const figures = (Array.isArray(value['figures']) ? value['figures'] : []).flatMap((figure) => {
    const url = isRecord(figure) ? str(figure['url'], 512) : undefined;
    return url === undefined ? [] : [{ url }];
  });
  const kp = (Array.isArray(value['knowledgePointIds']) ? value['knowledgePointIds'] : []).flatMap((id) => {
    const text = str(id, 64);
    return text === undefined ? [] : [text];
  });
  return { id, type, stem, options, figures, kp };
}

function parseKey(value: unknown): BankKey | undefined {
  if (!isRecord(value)) return undefined;
  const problemId = str(value['problemId'], 64);
  const kind = value['kind'];
  const answerLabel = str(value['answerLabel'], 2000);
  const status = value['answerStatus'];
  if (problemId === undefined || answerLabel === undefined) return undefined;
  if (kind !== 'choice' && kind !== 'number' && kind !== 'expression') return undefined;
  if (status !== 'corroborated' && status !== 'verified' && status !== 'reference') return undefined;
  const option = str(value['option'], 1);
  const text = str(value['text'], 200);
  if (kind === 'choice' ? option === undefined : text === undefined) return undefined;
  const solution = str(value['solution']);
  return {
    problemId,
    kind,
    answerLabel,
    answerStatus: status,
    ...(option === undefined ? {} : { option: option.toLowerCase() }),
    ...(text === undefined ? {} : { text }),
    ...(solution === undefined ? {} : { solution }),
  };
}

export class GatewayClient {
  private readonly base: string;
  private readonly token: string;
  private readonly fetchImpl: Fetch;
  private readonly timeoutMs: number;

  constructor(settings: GatewaySettings, fetchImpl: Fetch = fetch, timeoutMs = 10_000) {
    const base = normalizeGatewayUrl(settings.url);
    if (base === undefined) throw new GatewayError('网关地址不对（要 http:// 或 https:// 开头）');
    this.base = base;
    this.token = settings.token.trim();
    this.fetchImpl = fetchImpl;
    this.timeoutMs = timeoutMs;
  }

  private async request(path: string, init: RequestInit = {}): Promise<Response> {
    const headers = new Headers(init.headers);
    if (this.token !== '') headers.set('Authorization', `Bearer ${this.token}`);
    let response: Response;
    try {
      response = await this.fetchImpl(`${this.base}${path}`, {
        ...init,
        headers,
        redirect: 'error',
        signal: AbortSignal.timeout(this.timeoutMs),
      });
    } catch {
      throw new GatewayError('连不上网关：检查地址和网络');
    }
    if (response.ok) return response;
    const messages: Readonly<Record<number, string>> = {
      401: '网关不认这个令牌',
      403: '这个令牌不是大屏令牌，不能取答案',
      404: '网关上没有这个接口（网关可能要更新、重启）',
      429: '网关说取得太多了，等一会儿再试',
    };
    throw new GatewayError(messages[response.status] ?? `网关出错（${response.status}）`, response.status);
  }

  private async json(path: string, init?: RequestInit): Promise<Record<string, unknown>> {
    const body: unknown = await (await this.request(path, init)).json();
    if (!isRecord(body)) throw new GatewayError('网关的回复看不懂');
    return body;
  }

  /** 每个章级知识点有多少道选择题、填空题。 */
  async kps(): Promise<BankKp[]> {
    const body = await this.json('/v1/practice/kps');
    return (Array.isArray(body['kps']) ? body['kps'] : []).flatMap((item) => {
      const kp = isRecord(item) ? str(item['kp'], 64) : undefined;
      return kp === undefined || !isRecord(item) ? [] : [{ kp, choice: num(item['choice']), fill: num(item['fill']) }];
    });
  }

  /** 一个知识点的题目（不含答案），翻页。 */
  async problems(
    kp: string,
    type: 'choice' | 'fill',
    offset: number,
    limit: number,
  ): Promise<{ total: number; problems: BankProblem[] }> {
    const query = new URLSearchParams({ kp, type, offset: String(offset), limit: String(limit) });
    const body = await this.json(`/v1/practice/problems?${query.toString()}`);
    const problems = (Array.isArray(body['problems']) ? body['problems'] : []).flatMap((item) => {
      const problem = parseProblem(item);
      return problem === undefined ? [] : [problem];
    });
    return { total: num(body['total']), problems };
  }

  /** 按题号取题（每次最多 20 道，不含答案）。 */
  async problemsById(ids: readonly string[]): Promise<BankProblem[]> {
    const body = await this.json('/v1/practice/problems', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids }),
    });
    return (Array.isArray(body['problems']) ? body['problems'] : []).flatMap((item) => {
      const problem = parseProblem(item);
      return problem === undefined ? [] : [problem];
    });
  }

  /** 答案键（只认大屏令牌）。 */
  async keys(ids: readonly string[]): Promise<{ keys: BankKey[]; missing: string[] }> {
    const body = await this.json('/v1/classroom/keys', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ids }),
    });
    const keys = (Array.isArray(body['keys']) ? body['keys'] : []).flatMap((item) => {
      const key = parseKey(item);
      return key === undefined ? [] : [key];
    });
    const missing = (Array.isArray(body['missing']) ? body['missing'] : []).flatMap((id) => {
      const text = str(id, 64);
      return text === undefined ? [] : [text];
    });
    return { keys, missing };
  }

  /** 题目配图。只取网关自己的地址（相对路径，或者同一个来源），不跟着回复去取别处的东西。 */
  async file(url: string): Promise<Uint8Array> {
    const resolved = new URL(url, `${this.base}/`);
    if (resolved.origin !== new URL(this.base).origin) throw new GatewayError('配图地址不在网关上');
    const response = await this.request(`${resolved.pathname}${resolved.search}`);
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.length > 5 * 1024 * 1024) throw new GatewayError('配图太大');
    return bytes;
  }
}
