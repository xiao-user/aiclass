import { appendFileSync, existsSync, mkdirSync, renameSync, statSync, unlinkSync } from 'node:fs';
import { join } from 'node:path';

const DEFAULT_MAX_BYTES = 2 * 1024 * 1024;
const DEFAULT_MAX_FILES = 3;

export function redactSecrets(input: string): string {
  return input
    .replace(/Bearer\s+[A-Za-z0-9._~+/=-]{8,}/gi, 'Bearer [REDACTED]')
    .replace(
      /("(?:token|authorization|secret|password|gatewayToken|classroomToken)"\s*:\s*")[^"]+(")/gi,
      '$1[REDACTED]$2',
    )
    .replace(/\b((?:token|secret|password)=)[^\s&"']+/gi, '$1[REDACTED]');
}

function serializeDetail(detail: unknown): unknown {
  if (detail instanceof Error) {
    return {
      name: detail.name,
      message: redactSecrets(detail.message),
      ...(detail.stack ? { stack: redactSecrets(detail.stack) } : {}),
    };
  }
  if (typeof detail === 'string') return redactSecrets(detail);
  try {
    return JSON.parse(redactSecrets(JSON.stringify(detail))) as unknown;
  } catch {
    return redactSecrets(String(detail));
  }
}

export class RollingLogger {
  private readonly dir: string;
  private readonly file: string;
  private readonly maxBytes: number;
  private readonly maxFiles: number;

  constructor(dir: string, options?: { readonly maxBytes?: number; readonly maxFiles?: number }) {
    this.dir = dir;
    this.file = join(dir, 'board.log');
    this.maxBytes = options?.maxBytes ?? DEFAULT_MAX_BYTES;
    this.maxFiles = Math.max(1, options?.maxFiles ?? DEFAULT_MAX_FILES);
  }

  get logFile(): string {
    return this.file;
  }

  private rotateIfNeeded(incomingBytes: number): void {
    if (!existsSync(this.file)) return;
    if (statSync(this.file).size + incomingBytes <= this.maxBytes) return;
    const oldest = `${this.file}.${this.maxFiles}`;
    if (existsSync(oldest)) unlinkSync(oldest);
    for (let index = this.maxFiles - 1; index >= 1; index--) {
      const src = `${this.file}.${index}`;
      const dst = `${this.file}.${index + 1}`;
      if (existsSync(src)) renameSync(src, dst);
    }
    renameSync(this.file, `${this.file}.1`);
  }

  log(level: 'info' | 'warn' | 'error', event: string, detail?: unknown): void {
    const record = {
      ts: new Date().toISOString(),
      level,
      event,
      ...(detail === undefined ? {} : { detail: serializeDetail(detail) }),
    };
    const line = `${JSON.stringify(record)}\n`;
    try {
      mkdirSync(this.dir, { recursive: true });
      this.rotateIfNeeded(Buffer.byteLength(line));
      appendFileSync(this.file, line, 'utf8');
    } catch (error) {
      console.error('[diagnostics]', error);
    }
  }
}
