import { createHash, randomUUID } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { readFile, writeFile, rename, rm, access } from 'node:fs/promises';
import { join } from 'node:path';

export type ImageExtension = 'png' | 'jpg' | 'webp';

const MIME: Readonly<Record<ImageExtension, string>> = { png: 'image/png', jpg: 'image/jpeg', webp: 'image/webp' };
const URL_PATTERN = /^\/files\/([0-9a-f]{64})\.(png|jpg|webp)$/;
const MAX_CACHE_ENTRIES = 64;
const MAX_CACHE_BYTES = 64 * 1024 * 1024;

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

export function imageDimensions(bytes: Uint8Array): { readonly width: number; readonly height: number } | undefined {
  if (bytes.length >= 24 && bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4e && bytes[3] === 0x47) {
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const width = view.getUint32(16, false);
    const height = view.getUint32(20, false);
    return width > 0 && height > 0 ? { width, height } : undefined;
  }
  if (
    bytes.length >= 30 &&
    String.fromCharCode(...bytes.slice(0, 4)) === 'RIFF' &&
    String.fromCharCode(...bytes.slice(8, 12)) === 'WEBP'
  ) {
    const chunk = String.fromCharCode(...bytes.slice(12, 16));
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    if (chunk === 'VP8X' && bytes.length >= 30) {
      const width = 1 + (bytes[24]! | (bytes[25]! << 8) | (bytes[26]! << 16));
      const height = 1 + (bytes[27]! | (bytes[28]! << 8) | (bytes[29]! << 16));
      return { width, height };
    }
    if (chunk === 'VP8 ' && bytes.length >= 30 && bytes[23] === 0x9d && bytes[24] === 0x01 && bytes[25] === 0x2a) {
      const width = view.getUint16(26, true) & 0x3fff;
      const height = view.getUint16(28, true) & 0x3fff;
      return width > 0 && height > 0 ? { width, height } : undefined;
    }
    if (chunk === 'VP8L' && bytes.length >= 25 && bytes[20] === 0x2f) {
      const bits = view.getUint32(21, true);
      const width = (bits & 0x3fff) + 1;
      const height = ((bits >> 14) & 0x3fff) + 1;
      return { width, height };
    }
  }
  if (bytes.length >= 4 && bytes[0] === 0xff && bytes[1] === 0xd8) {
    let offset = 2;
    while (offset + 9 < bytes.length) {
      if (bytes[offset] !== 0xff) {
        offset++;
        continue;
      }
      const marker = bytes[offset + 1]!;
      if (marker === 0xd9 || marker === 0xda) break;
      if (marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc) {
        const height = (bytes[offset + 5]! << 8) | bytes[offset + 6]!;
        const width = (bytes[offset + 7]! << 8) | bytes[offset + 8]!;
        return width > 0 && height > 0 ? { width, height } : undefined;
      }
      const segmentLength = (bytes[offset + 2]! << 8) | bytes[offset + 3]!;
      if (segmentLength < 2) break;
      offset += 2 + segmentLength;
    }
  }
  return undefined;
}

export class FileStore {
  private readonly root: string;
  private readonly cache = new Map<string, { readonly bytes: Buffer; readonly mime: string }>();
  private cacheBytes = 0;
  private readonly pendingWrites = new Map<string, Promise<void>>();

  constructor(root: string) {
    this.root = join(root, 'files');
    mkdirSync(this.root, { recursive: true });
  }

  private remember(url: string, bytes: Buffer, mime: string): void {
    if (bytes.length > MAX_CACHE_BYTES / 2) return;
    const existing = this.cache.get(url);
    if (existing) {
      this.cache.delete(url);
      this.cacheBytes -= existing.bytes.length;
    }
    this.cache.set(url, { bytes, mime });
    this.cacheBytes += bytes.length;
    while (this.cache.size > MAX_CACHE_ENTRIES || this.cacheBytes > MAX_CACHE_BYTES) {
      const oldest = this.cache.keys().next().value;
      if (!oldest) break;
      const entry = this.cache.get(oldest)!;
      this.cache.delete(oldest);
      this.cacheBytes -= entry.bytes.length;
    }
  }

  put(bytes: Uint8Array, extension: ImageExtension): string {
    const hash = createHash('sha256').update(bytes).digest('hex');
    const url = `/files/${hash}.${extension}`;
    const path = join(this.root, `${hash}.${extension}`);
    const buffer = Buffer.isBuffer(bytes) ? bytes : Buffer.from(bytes);
    this.remember(url, buffer, MIME[extension]);
    if (!existsSync(path)) writeFileSync(path, buffer);
    return url;
  }

  putFast(bytes: Uint8Array, extension: ImageExtension): { readonly url: string; readonly written: Promise<void> } {
    const hash = createHash('sha256').update(bytes).digest('hex');
    const url = `/files/${hash}.${extension}`;
    const path = join(this.root, `${hash}.${extension}`);
    const buffer = Buffer.isBuffer(bytes) ? bytes : Buffer.from(bytes);
    this.remember(url, buffer, MIME[extension]);
    const existing = this.pendingWrites.get(url);
    if (existing) return { url, written: existing };
    const written = (async () => {
      if (existsSync(path)) return;
      const temp = join(this.root, `${randomUUID()}.tmp`);
      try {
        await writeFile(temp, buffer, { mode: 0o600 });
        await rename(temp, path);
      } finally {
        await rm(temp, { force: true });
      }
    })();
    this.pendingWrites.set(url, written);
    void written.finally(() => {
      if (this.pendingWrites.get(url) === written) this.pendingWrites.delete(url);
    });
    return { url, written };
  }

  get(url: string): { bytes: Buffer; mime: string } | undefined {
    const cached = this.cache.get(url);
    if (cached) return cached;
    const match = URL_PATTERN.exec(url);
    if (match === null) return undefined;
    const path = join(this.root, `${match[1]}.${match[2]}`);
    if (!existsSync(path)) return undefined;
    const entry = { bytes: readFileSync(path), mime: MIME[match[2] as ImageExtension] };
    this.remember(url, entry.bytes, entry.mime);
    return entry;
  }

  async putAsync(bytes: Uint8Array, extension: ImageExtension): Promise<string> {
    const { url, written } = this.putFast(bytes, extension);
    await written;
    return url;
  }

  async getAsync(url: string): Promise<{ bytes: Buffer; mime: string } | undefined> {
    const cached = this.cache.get(url);
    if (cached) return cached;
    const match = URL_PATTERN.exec(url);
    if (!match) return undefined;
    try {
      const entry = {
        bytes: await readFile(join(this.root, `${match[1]}.${match[2]}`)),
        mime: MIME[match[2] as ImageExtension],
      };
      this.remember(url, entry.bytes, entry.mime);
      return entry;
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code === 'ENOENT') return undefined;
      throw error;
    }
  }

  async hasAsync(url: string): Promise<boolean> {
    if (this.cache.has(url) || this.pendingWrites.has(url)) return true;
    const match = URL_PATTERN.exec(url);
    if (!match) return false;
    try {
      await access(join(this.root, `${match[1]}.${match[2]}`));
      return true;
    } catch {
      return false;
    }
  }

  async flush(): Promise<void> {
    await Promise.allSettled([...this.pendingWrites.values()]);
  }
}
