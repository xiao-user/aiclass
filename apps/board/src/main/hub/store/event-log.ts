import {
  closeSync,
  existsSync,
  fsyncSync,
  mkdirSync,
  openSync,
  readdirSync,
  readFileSync,
  truncateSync,
  writeSync,
} from 'node:fs';
import { join } from 'node:path';
import type { DomainEvent } from '../core/events';

const FILE_NAME = 'events.jsonl';

export class EventLog {
  private fd: number | undefined;
  readonly path: string;

  private constructor(path: string) {
    this.path = path;
    this.fd = openSync(path, 'a');
  }

  static create(root: string, lessonId: string): EventLog {
    const dir = join(root, 'lessons', lessonId);
    mkdirSync(dir, { recursive: true });
    const path = join(dir, FILE_NAME);
    if (existsSync(path)) throw new Error(`日志已存在：${path}`);
    return new EventLog(path);
  }

  static open(path: string): { log: EventLog; events: DomainEvent[] } {
    const text = readFileSync(path, 'utf8');
    const lines = text.split('\n');
    const events: DomainEvent[] = [];
    let validBytes = 0;
    let needsNewline = false;
    for (let i = 0; i < lines.length; i += 1) {
      const line = lines[i]!;
      const isLast = i === lines.length - 1;
      if (line === '') {
        if (!isLast) throw new Error(`${path}: 第 ${i + 1} 行是空的`);
        continue;
      }
      try {
        events.push(JSON.parse(line) as DomainEvent);
        if (isLast) needsNewline = true;
        validBytes += Buffer.byteLength(line, 'utf8') + 1;
      } catch (error) {
        if (!isLast) throw new Error(`${path}: 第 ${i + 1} 行不是合法的 JSON`, { cause: error });
        truncateSync(path, validBytes);
      }
    }
    const log = new EventLog(path);
    if (needsNewline) {
      writeSync(log.fd!, '\n');
      fsyncSync(log.fd!);
    }
    return { log, events };
  }

  append(events: readonly DomainEvent[]): void {
    if (events.length === 0) return;
    if (this.fd === undefined) throw new Error('日志已关闭');
    const text = events.map((event) => `${JSON.stringify(event)}\n`).join('');
    writeSync(this.fd, text);
    fsyncSync(this.fd);
  }

  close(): void {
    if (this.fd !== undefined) {
      closeSync(this.fd);
      this.fd = undefined;
    }
  }

  static unfinished(root: string): string[] {
    const dir = join(root, 'lessons');
    if (!existsSync(dir)) return [];
    return readdirSync(dir)
      .map((name) => join(dir, name, FILE_NAME))
      .filter((path) => existsSync(path))
      .filter((path) => {
        const lines = readFileSync(path, 'utf8').trimEnd().split('\n');
        const last = lines.at(-1);
        try {
          return last !== undefined && last !== '' && (JSON.parse(last) as DomainEvent).t !== 'lesson.ended';
        } catch {
          return true;
        }
      })
      .map((path) => {
        try {
          const first = JSON.parse(readFileSync(path, 'utf8').split('\n')[0]!) as DomainEvent;
          return { path, at: first.t === 'lesson.started' && Number.isFinite(first.at) ? first.at : 0 };
        } catch {
          return { path, at: 0 };
        }
      })
      .sort((a, b) => b.at - a.at || b.path.localeCompare(a.path))
      .map(({ path }) => path);
  }
}
