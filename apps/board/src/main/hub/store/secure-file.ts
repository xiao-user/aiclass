import { randomUUID } from 'node:crypto';
import { mkdir, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { dirname } from 'node:path';

export interface SecretBox {
  encrypt(plain: string): Promise<Buffer>;
  decrypt(data: Buffer): Promise<{ result: string; shouldReEncrypt: boolean }>;
}

export class SecureJsonFile<T> {
  private readonly path: string;
  private readonly box: SecretBox;

  constructor(path: string, box: SecretBox) {
    this.path = path;
    this.box = box;
  }

  async read(rotateKey = true): Promise<T | undefined> {
    let encrypted: Buffer;
    try {
      encrypted = await readFile(this.path);
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
      throw error;
    }
    const { result, shouldReEncrypt } = await this.box.decrypt(encrypted);
    const value = JSON.parse(result) as T;
    if (rotateKey && shouldReEncrypt) {
      try {
        await this.write(value);
      } catch (error) {
        console.warn('[secure storage key rotation]', error);
      }
    }
    return value;
  }

  async write(value: T): Promise<void> {
    const encrypted = await this.box.encrypt(JSON.stringify(value));
    await mkdir(dirname(this.path), { recursive: true });
    const temp = `${this.path}.${randomUUID()}.tmp`;
    try {
      await writeFile(temp, encrypted, { mode: 0o600, flag: 'wx' });
      await rename(temp, this.path);
    } finally {
      await rm(temp, { force: true });
    }
  }
}
