import Ajv2020 from 'ajv/dist/2020.js';
import type { ArchiveIndex, ArchivedLesson } from '../../shared/exercise-archive';
import type { DiscoveredClass } from '../../shared/ipc-contract';
import archiveSchema from './archive-v1.schema.json';
import type { ExerciseArchive } from './exercise-archive';

export interface GatewaySettings {
  readonly url: string;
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

const archiveSchemas = new Ajv2020().addSchema(archiveSchema, 'archive-v1');
const validArchiveIndex = archiveSchemas.compile<ArchiveIndex>({ $ref: 'archive-v1#/$defs/ArchiveIndex' });
const validArchivedLesson = archiveSchemas.compile<ArchivedLesson>({ $ref: 'archive-v1#/$defs/ArchivedLesson' });
const validArchive = archiveSchemas.compile<ExerciseArchive>({ $ref: 'archive-v1#/$defs/Archive' });

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);
const str = (value: unknown, max = 8000): string | undefined =>
  typeof value === 'string' && value.length <= max ? value : undefined;
const num = (value: unknown): number => (typeof value === 'number' && Number.isFinite(value) ? value : 0);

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

  async archiveIndex(offset: number): Promise<ArchiveIndex> {
    const body: unknown = await this.json(`/v1/classroom/archives?offset=${offset}`);
    if (!validArchiveIndex(body)) throw new GatewayError('练习历史列表格式不完整');
    return {
      lessons: body.lessons.map((lesson) => ({
        ...lesson,
        title: lesson.title ?? null,
        endedAt: lesson.endedAt ?? null,
      })),
      more: body.more,
    };
  }

  async verifyArchiveImport(): Promise<void> {
    const response = await this.request('/v1/classroom/archives?offset=0');
    const supported = response.headers.get('X-AIClass-Archive-Capabilities') === 'insert-only';
    await response.body?.cancel();
    if (!supported) throw new GatewayError('网关尚未支持保留已有归档的导入');
  }

  async archivedLesson(lessonId: string): Promise<ArchivedLesson> {
    const body: unknown = await this.json(`/v1/classroom/archives/${encodeURIComponent(lessonId)}`);
    if (!validArchivedLesson(body) || body.lessonId !== lessonId)
      throw new GatewayError('练习历史格式无效，请检查大屏端和网关版本');
    return { lessonId, exercises: body.exercises, items: body.items };
  }

  async saveArchive(archive: ExerciseArchive, insertOnly = false): Promise<void> {
    if (!validArchive(archive)) throw new GatewayError('本地练习归档格式无效', 422);
    await this.request(`/v1/classroom/archives/${encodeURIComponent(archive.lessonId)}`, {
      method: 'PUT',
      headers: { 'Content-Type': 'application/json', ...(insertOnly ? { 'If-None-Match': '*' } : {}) },
      body: JSON.stringify(archive),
    });
  }

  async saveArchiveFigure(name: string, bytes: Uint8Array): Promise<void> {
    await this.request(`/v1/classroom/archive-figures/${encodeURIComponent(name)}`, {
      method: 'PUT',
      body: new Uint8Array(bytes),
    });
  }

  async archiveFigure(name: string): Promise<Response> {
    return this.request(`/v1/classroom/archive-figures/${encodeURIComponent(name)}`);
  }

  async classes(): Promise<DiscoveredClass[]> {
    const body = await this.json('/v1/classroom/discovery/classes');
    if (!Array.isArray(body['classes'])) throw new GatewayError('班级资料不完整');
    return body['classes'].flatMap((value) => {
      if (
        !isRecord(value) ||
        typeof value['school'] !== 'string' ||
        typeof value['className'] !== 'string' ||
        !['grade7', 'grade8', 'grade9'].includes(String(value['grade'])) ||
        !Array.isArray(value['students'])
      )
        return [];
      const students = value['students'].flatMap((student) => {
        if (
          !isRecord(student) ||
          typeof student['deviceId'] !== 'string' ||
          !/^[0-9a-f-]{36}$/i.test(student['deviceId']) ||
          typeof student['seat'] !== 'string' ||
          !/^[1-9][0-9]{0,2}$/.test(student['seat']) ||
          typeof student['name'] !== 'string' ||
          student['name'].trim() === '' ||
          student['name'].length > 20
        )
          return [];
        return [{ deviceId: student['deviceId'], seat: student['seat'], name: student['name'] }];
      });
      return [{ school: value['school'], grade: String(value['grade']), className: value['className'], students }];
    });
  }

  async publishRoom(room: {
    roomId: string;
    school: string;
    grade: string;
    className: string;
    link: string;
    active: boolean;
  }): Promise<void> {
    await this.json('/v1/classroom/discovery/rooms', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(room),
    });
  }

  async kps(): Promise<BankKp[]> {
    const body = await this.json('/v1/practice/kps');
    return (Array.isArray(body['kps']) ? body['kps'] : []).flatMap((item) => {
      const kp = isRecord(item) ? str(item['kp'], 64) : undefined;
      return kp === undefined || !isRecord(item) ? [] : [{ kp, choice: num(item['choice']), fill: num(item['fill']) }];
    });
  }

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

  async file(url: string): Promise<Uint8Array> {
    const resolved = new URL(url, `${this.base}/`);
    if (resolved.origin !== new URL(this.base).origin) throw new GatewayError('配图地址不在网关上');
    const response = await this.request(`${resolved.pathname}${resolved.search}`);
    const bytes = new Uint8Array(await response.arrayBuffer());
    if (bytes.length > 5 * 1024 * 1024) throw new GatewayError('配图太大');
    return bytes;
  }
}
