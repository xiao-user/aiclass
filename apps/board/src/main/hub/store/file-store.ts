// 按内容存文件：配图、画布截图、学生上传的照片都存成 <sha256>.<扩展名>，地址就是 /files/<sha256>.<扩展名>（协议的 FileUrl）。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

export type ImageExtension = 'png' | 'jpg' | 'webp';

const MIME: Readonly<Record<ImageExtension, string>> = { png: 'image/png', jpg: 'image/jpeg', webp: 'image/webp' };
const URL_PATTERN = /^\/files\/([0-9a-f]{64})\.(png|jpg|webp)$/;

/** 看文件头判断图片类型；不是这三种就返回 undefined（不信任上传时自报的类型）。 */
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

  /** 存一张图，返回 /files/… 地址。同样的内容只存一份。 */
  put(bytes: Uint8Array, extension: ImageExtension): string {
    const hash = createHash('sha256').update(bytes).digest('hex');
    const path = join(this.root, `${hash}.${extension}`);
    if (!existsSync(path)) writeFileSync(path, bytes);
    return `/files/${hash}.${extension}`;
  }

  /** 按地址读；地址格式不对或文件不存在返回 undefined。 */
  get(url: string): { bytes: Buffer; mime: string } | undefined {
    const match = URL_PATTERN.exec(url);
    if (match === null) return undefined;
    const path = join(this.root, `${match[1]}.${match[2]}`);
    if (!existsSync(path)) return undefined;
    return { bytes: readFileSync(path), mime: MIME[match[2] as ImageExtension] };
  }
}
