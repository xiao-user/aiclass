// 加密存一个 JSON 文件（名册、设备绑定、证书私钥）。
// 加密由 SecretBox 做：正式环境是 Electron 的 safeStorage（Windows 上是 DPAPI，A 的 P21）；
// 它防不住同一个 Windows 用户下的其他程序，所以文件只放在应用自己的数据目录里（G 第 6 节）。
import { existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

export interface SecretBox {
  encrypt(plain: string): Buffer;
  decrypt(data: Buffer): string;
}

/** 不加密的实现：只给测试和命令行模拟用。 */
export const plainSecretBox: SecretBox = {
  encrypt: (plain) => Buffer.from(plain, 'utf8'),
  decrypt: (data) => data.toString('utf8'),
};

export class SecureJsonFile<T> {
  private readonly path: string;
  private readonly box: SecretBox;

  constructor(path: string, box: SecretBox) {
    this.path = path;
    this.box = box;
  }

  read(): T | undefined {
    if (!existsSync(this.path)) return undefined;
    return JSON.parse(this.box.decrypt(readFileSync(this.path))) as T;
  }

  /** 先写临时文件再改名，写到一半断电也不会留下坏文件。 */
  write(value: T): void {
    mkdirSync(dirname(this.path), { recursive: true });
    const temp = `${this.path}.tmp`;
    writeFileSync(temp, this.box.encrypt(JSON.stringify(value)), { mode: 0o600 });
    renameSync(temp, this.path);
  }
}
