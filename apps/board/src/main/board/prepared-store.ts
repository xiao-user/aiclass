import { createHash, randomUUID } from 'node:crypto';
import { join } from 'node:path';
import { parsePreparedSet } from '../../shared/commands';
import {
  EMPTY_PREPARED,
  type PracticeModule,
  type PreparedSet,
  type PreparedFolder,
  type PreparedIndex,
  type PreparedLibrary,
} from '../../shared/prepared';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { SerialQueue } from '../serial-queue';

function folder(
  name: string,
  value: PreparedSet = EMPTY_PREPARED,
  meta?: { readonly module?: PracticeModule; readonly subject?: string },
): PreparedFolder {
  const subject = meta?.subject?.trim();
  return {
    ...value,
    id: randomUUID(),
    name: name.trim(),
    ...(meta?.module ? { module: meta.module } : {}),
    ...(subject ? { subject } : {}),
    revision: 0,
    updatedAt: Date.now(),
  };
}
export function parsePreparedFolder(value: unknown): PreparedFolder | undefined {
  if (!value || typeof value !== 'object') return;
  const item = value as Record<string, unknown>;
  const content = parsePreparedSet(item);
  if (
    !content ||
    typeof item['id'] !== 'string' ||
    !item['id'].length ||
    item['id'].length > 64 ||
    typeof item['name'] !== 'string' ||
    !item['name'].trim().length ||
    item['name'].length > 80 ||
    (item['module'] !== undefined && item['module'] !== 'quiz' && item['module'] !== 'interactive') ||
    (item['subject'] !== undefined && (typeof item['subject'] !== 'string' || item['subject'].length > 32)) ||
    typeof item['revision'] !== 'number' ||
    !Number.isSafeInteger(item['revision']) ||
    item['revision'] < 0 ||
    typeof item['updatedAt'] !== 'number' ||
    !Number.isFinite(item['updatedAt'])
  )
    return;
  return {
    ...content,
    id: item['id'],
    name: item['name'],
    ...(item['module'] !== undefined ? { module: item['module'] } : {}),
    ...(item['subject'] !== undefined && item['subject'].trim() ? { subject: item['subject'].trim() } : {}),
    revision: item['revision'],
    updatedAt: item['updatedAt'],
  };
}

function library(value: unknown): PreparedLibrary | undefined {
  if (!value || typeof value !== 'object') return;
  const data = value as Record<string, unknown>;
  if (
    data['version'] !== 2 ||
    !Array.isArray(data['folders']) ||
    !data['folders'].length ||
    data['folders'].length > 100
  )
    return;
  const folders: PreparedFolder[] = [];
  for (const raw of data['folders'] as unknown[]) {
    const parsed = parsePreparedFolder(raw);
    if (!parsed) return;
    folders.push(parsed);
  }
  if (
    typeof data['activeId'] !== 'string' ||
    !folders.some((item) => item.id === data['activeId']) ||
    new Set(folders.map((item) => item.id)).size !== folders.length
  )
    return;
  return { version: 2, activeId: data['activeId'], folders };
}
export class PreparedStore {
  private readonly writes = new SerialQueue();
  private readonly file: SecureJsonFile<PreparedLibrary>;
  private value: PreparedLibrary;
  private transient: boolean;

  private constructor(file: SecureJsonFile<PreparedLibrary>, value: PreparedLibrary, transient = false) {
    this.file = file;
    this.value = value;
    this.transient = transient;
  }

  static async open(dataDir: string, box: SecretBox, strict = false): Promise<PreparedStore> {
    const file = new SecureJsonFile<PreparedLibrary>(join(dataDir, 'prepared.bin'), box);
    let raw: unknown;
    try {
      raw = await file.read();
    } catch (error) {
      if (strict) throw error;
      console.warn('[prepared restore]', error);
    }
    const restored = library(raw);
    if (restored) return new PreparedStore(file, restored);
    const legacy = parsePreparedSet(raw);
    if (strict && raw !== undefined && legacy === undefined) throw new Error('云端题组存储格式无效');
    const initial = legacy ? folder('已保存备题', legacy) : folder(new Date().toLocaleDateString('zh-CN'));
    const value = { version: 2, activeId: initial.id, folders: [initial] } as const;
    if (legacy !== undefined) {
      try {
        await file.write(value);
      } catch (error) {
        console.warn('[prepared migration]', error);
      }
    }
    return new PreparedStore(file, value, raw === undefined);
  }

  static async readMigrationSource(dataDir: string, box: SecretBox): Promise<readonly PreparedFolder[]> {
    const raw = await new SecureJsonFile<unknown>(join(dataDir, 'prepared.bin'), box).read(false);
    if (raw === undefined) return [];
    const restored = library(raw);
    if (restored)
      return [...restored.folders].sort(
        (a, b) => Number(b.id === restored.activeId) - Number(a.id === restored.activeId),
      );
    const legacy = parsePreparedSet(raw);
    if (!legacy) throw new Error('本机题组格式无法识别');
    const hash = createHash('sha256').update(JSON.stringify(legacy)).digest('hex');
    return [{ ...legacy, id: `legacy-${hash.slice(0, 48)}`, name: '已保存备题', revision: 0, updatedAt: 0 }];
  }
  get active(): PreparedFolder {
    return this.folder(this.value.activeId);
  }
  get state(): PreparedSet {
    const { drafts, timerSeconds, allowChange } = this.active;
    return { drafts, timerSeconds, allowChange };
  }
  get index(): PreparedIndex {
    return {
      activeId: this.value.activeId,
      folders: [...this.value.folders]
        .sort((a, b) => b.updatedAt - a.updatedAt)
        .map(({ id, name, module, subject, updatedAt, revision, drafts }) => ({
          id,
          name,
          ...(module ? { module } : {}),
          ...(subject ? { subject } : {}),
          updatedAt,
          revision,
          count: drafts.length,
        })),
    };
  }
  folder(id: string): PreparedFolder {
    const found = this.value.folders.find((item) => item.id === id);
    if (!found) throw new Error('备课文件夹已删除，请重新选择');
    return found;
  }
  private commit(change: () => PreparedLibrary): Promise<void> {
    return this.writes.run(async () => {
      const next = change();
      if (next === this.value) return;
      await this.file.write(next);
      this.value = next;
      this.transient = false;
    });
  }
  importFolder(value: PreparedFolder): Promise<void> {
    return this.commit(() => {
      const existing = this.value.folders.find((folder) => folder.id === value.id);
      if (existing) {
        if (JSON.stringify(parsePreparedFolder(existing)) !== JSON.stringify(value))
          throw new Error('云端已有同一题组的新版本，已保留云端版本');
        return this.value;
      }
      if (this.value.folders.length >= 100) throw new Error('云端题组已满');
      return this.transient
        ? { ...this.value, activeId: value.id, folders: [value] }
        : { ...this.value, folders: [...this.value.folders, value] };
    });
  }
  save(value: PreparedSet, id = this.value.activeId, revision?: number): Promise<void> {
    return this.commit(() => {
      const valid = parsePreparedSet(value);
      const previous = this.folder(id);
      if (!valid) throw new Error('备课格式无效');
      if (revision !== undefined && previous.revision !== revision) throw new Error('文件夹已在其他窗口更新，请重试');
      const next = { ...previous, ...valid, revision: previous.revision + 1, updatedAt: Date.now() };
      return { ...this.value, folders: this.value.folders.map((item) => (item.id === id ? next : item)) };
    });
  }
  create(name: string, meta?: { readonly module?: PracticeModule; readonly subject?: string }): Promise<void> {
    return this.commit(() => {
      if (this.value.folders.length >= 100) throw new Error('文件夹已满，请先整理备课');
      const next = folder(name, EMPTY_PREPARED, meta);
      return { ...this.value, activeId: next.id, folders: [next, ...this.value.folders] };
    });
  }
  select(id: string): Promise<void> {
    return this.commit(() => {
      this.folder(id);
      return id === this.value.activeId ? this.value : { ...this.value, activeId: id };
    });
  }
  rename(id: string, name: string): Promise<void> {
    return this.commit(() => {
      this.folder(id);
      return {
        ...this.value,
        folders: this.value.folders.map((item) =>
          item.id === id ? { ...item, name: name.trim(), updatedAt: Date.now() } : item,
        ),
      };
    });
  }
  delete(id: string): Promise<void> {
    return this.commit(() => {
      this.folder(id);
      let folders = this.value.folders.filter((item) => item.id !== id);
      if (!folders.length) folders = [folder(new Date().toLocaleDateString('zh-CN'))];
      return { ...this.value, folders, activeId: id === this.value.activeId ? folders[0]!.id : this.value.activeId };
    });
  }
}
