// 一节课一个事件日志（JSON Lines，只追加）：每批事件写完先 fsync 再生效、再发给学生（F 第 4 节）。
// 断电时最后一行可能只写了一半：打开时丢掉不完整的最后一行；中间的行坏了就报错（不悄悄吞掉数据）。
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

  /** 新开一节课的日志（目录 lessons/<lessonId>/）。 */
  static create(root: string, lessonId: string): EventLog {
    const dir = join(root, 'lessons', lessonId);
    mkdirSync(dir, { recursive: true });
    const path = join(dir, FILE_NAME);
    if (existsSync(path)) throw new Error(`日志已存在：${path}`);
    return new EventLog(path);
  }

  /** 打开已有的日志，读出全部事件；最后一行不完整就截掉。 */
  static open(path: string): { log: EventLog; events: DomainEvent[] } {
    const text = readFileSync(path, 'utf8');
    const lines = text.split('\n');
    const events: DomainEvent[] = [];
    let validBytes = 0;
    for (let i = 0; i < lines.length; i += 1) {
      const line = lines[i]!;
      const isLast = i === lines.length - 1;
      if (line === '') {
        if (!isLast) throw new Error(`${path}: 第 ${i + 1} 行是空的`);
        continue;
      }
      try {
        events.push(JSON.parse(line) as DomainEvent);
        validBytes += Buffer.byteLength(line, 'utf8') + 1;
      } catch (error) {
        // 只有最后一行（没有换行结尾、写到一半）可以丢；中间坏了说明文件被改过
        if (!isLast) throw new Error(`${path}: 第 ${i + 1} 行不是合法的 JSON`, { cause: error });
        truncateSync(path, validBytes);
      }
    }
    return { log: new EventLog(path), events };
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

  /** 没下课就中断的课（大屏端崩溃或断电后重启时接着上）。按目录名倒序，最近的在前。 */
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
      .sort()
      .reverse();
  }
}
