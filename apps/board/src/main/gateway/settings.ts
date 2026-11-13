// 网关地址和大屏令牌：令牌是秘密，和名册、证书一样加密存在中枢的数据目录里（SecretBox）。
import { join } from 'node:path';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { normalizeGatewayUrl, type GatewaySettings } from './client';

export class GatewaySettingsStore {
  private readonly file: SecureJsonFile<GatewaySettings>;

  constructor(dataDir: string, box: SecretBox) {
    this.file = new SecureJsonFile(join(dataDir, 'gateway.bin'), box);
  }

  read(): GatewaySettings | undefined {
    try {
      const value = this.file.read();
      if (value === undefined || typeof value.token !== 'string') return undefined;
      const url = normalizeGatewayUrl(String(value.url));
      return url === undefined ? undefined : { url, token: value.token };
    } catch {
      // 换了电脑、钥匙串不认：当没设过，老师重新填一次
      return undefined;
    }
  }

  write(settings: GatewaySettings): void {
    this.file.write(settings);
  }
}
