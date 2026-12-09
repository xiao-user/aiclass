import { createHash, createHmac, randomUUID } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import type { CosConfig } from '../config.js';

export interface PresignedUpload {
  readonly mode: 'cos' | 'local';
  readonly key: string;
  readonly uploadUrl: string;
  readonly uploadMethod: 'PUT';
  readonly uploadHeaders: Readonly<Record<string, string>>;
  readonly readUrl: string;
  readonly expiresAt: number;
}

const MIME_TO_EXT: Readonly<Record<string, string>> = {
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/webp': 'webp',
};

function cosEncode(value: string): string {
  return encodeURIComponent(value).replace(/[!'()*]/g, (c) => `%${c.charCodeAt(0).toString(16).toUpperCase()}`);
}

export function signCosUrl(
  config: CosConfig,
  method: 'GET' | 'PUT',
  objectKey: string,
  options: {
    readonly expireSeconds?: number;
    readonly contentType?: string;
    readonly nowSeconds?: number;
  } = {},
): string {
  const now = options.nowSeconds ?? Math.floor(Date.now() / 1000);
  const end = now + (options.expireSeconds ?? 300);
  const keyTime = `${now};${end}`;
  const normalizedKey = objectKey.startsWith('/') ? objectKey : `/${objectKey}`;
  const host = `${config.bucket}.cos.${config.region}.myqcloud.com`;

  const headers: Record<string, string> = { host };
  if (method === 'PUT' && options.contentType) {
    headers['content-type'] = options.contentType;
  }
  const sortedHeaderKeys = Object.keys(headers).sort();
  const headerList = sortedHeaderKeys.join(';');
  const httpHeaders = sortedHeaderKeys.map((k) => `${cosEncode(k)}=${cosEncode(headers[k]!)}`).join('&');

  const httpString = `${method.toLowerCase()}\n${normalizedKey}\n\n${httpHeaders}\n`;
  const sha1HttpString = createHash('sha1').update(httpString).digest('hex');
  const stringToSign = `sha1\n${keyTime}\n${sha1HttpString}\n`;
  const signKey = createHmac('sha1', config.secretKey).update(keyTime).digest('hex');
  const signature = createHmac('sha1', signKey).update(stringToSign).digest('hex');

  const params = new URLSearchParams({
    'q-sign-algorithm': 'sha1',
    'q-ak': config.secretId,
    'q-sign-time': keyTime,
    'q-key-time': keyTime,
    'q-header-list': headerList,
    'q-url-param-list': '',
    'q-signature': signature,
  });
  return `https://${host}${normalizedKey}?${params.toString()}`;
}

export class MediaStorage {
  private readonly cos: CosConfig | undefined;
  private readonly publicOrigin: string;
  private readonly localDir: string;
  private readonly localIndex = new Map<string, string>();

  constructor(options: { readonly cos?: CosConfig; readonly publicOrigin: string; readonly localDir: string }) {
    this.cos = options.cos;
    this.publicOrigin = options.publicOrigin.replace(/\/+$/, '');
    this.localDir = options.localDir;
  }

  get isCosEnabled(): boolean {
    return this.cos !== undefined;
  }

  presignUpload(
    scope: 'figures' | 'submissions' | 'screen',
    mime: string,
    ownerId: string,
    nowSeconds = Math.floor(Date.now() / 1000),
  ): PresignedUpload | undefined {
    const ext = MIME_TO_EXT[mime];
    if (!ext) return undefined;
    const key = `${scope}/${ownerId}/${randomUUID()}.${ext}`;
    const expireSeconds = 300;
    const expiresAt = (nowSeconds + expireSeconds) * 1000;

    if (this.cos) {
      const uploadUrl = signCosUrl(this.cos, 'PUT', key, {
        expireSeconds,
        contentType: mime,
        nowSeconds,
      });
      const readUrl = this.cos.cdnBase
        ? `${this.cos.cdnBase}/${key}`
        : signCosUrl(this.cos, 'GET', key, { expireSeconds: 7 * 24 * 3600, nowSeconds });
      return {
        mode: 'cos',
        key,
        uploadUrl,
        uploadMethod: 'PUT',
        uploadHeaders: { 'content-type': mime },
        readUrl,
        expiresAt,
      };
    }

    this.localIndex.set(key, mime);
    const encoded = encodeURIComponent(key);
    return {
      mode: 'local',
      key,
      uploadUrl: `${this.publicOrigin}/v2/media/upload/${encoded}`,
      uploadMethod: 'PUT',
      uploadHeaders: { 'content-type': mime },
      readUrl: `${this.publicOrigin}/v2/media/object/${encoded}`,
      expiresAt,
    };
  }

  async putLocal(key: string, bytes: Buffer, mime: string): Promise<boolean> {
    if (!/^(figures|submissions|screen)\/[A-Za-z0-9_-]+\/[a-f0-9-]+\.(png|jpg|webp)$/.test(key)) {
      return false;
    }
    if (!MIME_TO_EXT[mime]) return false;
    await mkdir(this.localDir, { recursive: true, mode: 0o700 });
    const flatName = key.replace(/\//g, '__');
    await writeFile(join(this.localDir, flatName), bytes);
    this.localIndex.set(key, mime);
    return true;
  }

  async getLocal(key: string): Promise<{ readonly bytes: Buffer; readonly mime: string } | undefined> {
    if (!/^(figures|submissions|screen)\/[A-Za-z0-9_-]+\/[a-f0-9-]+\.(png|jpg|webp)$/.test(key)) {
      return undefined;
    }
    const flatName = key.replace(/\//g, '__');
    try {
      const bytes = await readFile(join(this.localDir, flatName));
      const ext = key.split('.').pop();
      const mime =
        this.localIndex.get(key) ?? (ext === 'jpg' ? 'image/jpeg' : ext === 'webp' ? 'image/webp' : 'image/png');
      return { bytes, mime };
    } catch {
      return undefined;
    }
  }

  presignRead(key: string, nowSeconds = Math.floor(Date.now() / 1000)): string | undefined {
    if (!this.cos) return `${this.publicOrigin}/v2/media/object/${encodeURIComponent(key)}`;
    return this.cos.cdnBase
      ? `${this.cos.cdnBase}/${key}`
      : signCosUrl(this.cos, 'GET', key, { expireSeconds: 3600, nowSeconds });
  }
}
