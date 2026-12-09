import { existsSync, mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, describe, expect, it } from 'vitest';
import { RollingLogger, redactSecrets } from '../src/main/diagnostics';

const dirs: string[] = [];
function tempDir(): string {
  const dir = mkdtempSync(join(tmpdir(), 'board-diag-'));
  dirs.push(dir);
  return dir;
}

afterEach(() => {
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

describe('diagnostics rolling logger', () => {
  it('redacts bearer tokens and secret fields before writing', () => {
    const redacted = redactSecrets('Authorization: Bearer super_secret_token_12345 {"token":"abc987654321"}');
    expect(redacted).not.toContain('super_secret_token_12345');
    expect(redacted).not.toContain('abc987654321');
    expect(redacted).toContain('[REDACTED]');
  });

  it('rotates log files when exceeding maxBytes and caps retained generations', () => {
    const dir = tempDir();
    const logger = new RollingLogger(dir, { maxBytes: 180, maxFiles: 2 });
    for (let i = 0; i < 8; i++) {
      logger.log('error', `event-${i}`, { token: 'secret-token-value-123456', payload: 'x'.repeat(80) });
    }
    const primary = join(dir, 'board.log');
    expect(existsSync(primary)).toBe(true);
    expect(existsSync(`${primary}.1`)).toBe(true);
    expect(existsSync(`${primary}.2`)).toBe(true);
    expect(existsSync(`${primary}.3`)).toBe(false);
    const content = readFileSync(primary, 'utf8');
    expect(content).not.toContain('secret-token-value-123456');
    expect(content).toContain('[REDACTED]');
  });
});
