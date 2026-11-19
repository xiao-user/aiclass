import { createHash, randomUUID } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { readFile, writeFile, rename, rm, access } from 'node:fs/promises';
import { join } from 'node:path';

export type ImageExtension = 'png' | 'jpg' | 'webp';

const MIME: Readonly<Record<ImageExtension, string>> = { png: 'image/png', jpg: 'image/jpeg', webp: 'image/webp' };
const URL_PATTERN = /^\/files\/([0-9a-f]{64})\.(png|jpg|webp)$/;

export function sniffImage(bytes: Uint8Array): ImageExtension | undefined {
  if (bytes.length >= 8 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47)
    return 'png';
  if (bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) return 'jpg';
  if (
    bytes.length >= 12 &&
    String.fromCharCode(...bytes.slice(0, 4)) === 'RIFF' &&
    String.fromCharCode(...bytes.slice(8, 12)) === 'WEBP'
  ) {
    return 'webp';
  }
  return undefined;
}

export class FileStore {
  private readonly root: string;

  constructor(root: string) {
    this.root = join(root, 'files');
    mkdirSync(this.root, { recursive: true });
  }

  put(bytes: Uint8Array, extension: ImageExtension): string {
    const hash = createHash('sha256').update(bytes).digest('hex');
    const path = join(this.root, `${hash}.${extension}`);
    if (!existsSync(path)) writeFileSync(path, bytes);
    return `/files/${hash}.${extension}`;
  }

  get(url: string): { bytes: Buffer; mime: string } | undefined {
    const match = URL_PATTERN.exec(url);
    if (match === null) return undefined;
    const path = join(this.root, `${match[1]}.${match[2]}`);
    if (!existsSync(path)) return undefined;
    return { bytes: readFileSync(path), mime: MIME[match[2] as ImageExtension] };
  }

  async putAsync(bytes: Uint8Array, extension: ImageExtension): Promise<string> {
    const hash = createHash('sha256').update(bytes).digest('hex');
    const path = join(this.root, `${hash}.${extension}`);
    if (!existsSync(path)) {
      const temp = join(this.root, `${randomUUID()}.tmp`);
      try {
        await writeFile(temp, bytes, { mode: 0o600 });
        await rename(temp, path);
      } finally {
        await rm(temp, { force: true });
      }
    }
    return `/files/${hash}.${extension}`;
  }

  async getAsync(url: string): Promise<{ bytes: Buffer; mime: string } | undefined> {
    const match = URL_PATTERN.exec(url);
    if (!match) return undefined;
    try {
      return {
        bytes: await readFile(join(this.root, `${match[1]}.${match[2]}`)),
        mime: MIME[match[2] as ImageExtension],
      };
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
      throw error;
    }
  }
  async hasAsync(url: string): Promise<boolean> {
    const match = URL_PATTERN.exec(url);
    if (!match) return false;
    try {
      await access(join(this.root, `${match[1]}.${match[2]}`));
      return true;
    } catch {
      return false;
    }
  }
}
