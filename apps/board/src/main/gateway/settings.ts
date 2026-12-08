import { join } from 'node:path';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { SerialQueue } from '../serial-queue';
import { normalizeGatewayUrl, type GatewaySettings } from './client';

export class GatewaySettingsStore {
  private readonly writes = new SerialQueue();
  private readonly file: SecureJsonFile<GatewaySettings>;
  private value: GatewaySettings | undefined;

  private constructor(file: SecureJsonFile<GatewaySettings>, value: GatewaySettings | undefined) {
    this.file = file;
    this.value = value;
  }

  static async open(dataDir: string, box: SecretBox, cloud = false): Promise<GatewaySettingsStore> {
    const file = new SecureJsonFile<GatewaySettings>(join(dataDir, cloud ? 'gateway-cloud.bin' : 'gateway.bin'), box);
    let settings: GatewaySettings | undefined;
    try {
      const stored = await file.read();
      if (stored !== undefined && typeof stored.token === 'string') {
        const url = normalizeGatewayUrl(String(stored.url));
        if (url !== undefined) settings = { url, token: stored.token };
      }
    } catch (error) {
      console.warn('[gateway settings restore]', error);
    }
    return new GatewaySettingsStore(file, settings);
  }

  get settings(): GatewaySettings | undefined {
    return this.value;
  }

  write(settings: GatewaySettings): Promise<void> {
    return this.writes.run(async () => {
      await this.file.write(settings);
      this.value = settings;
    });
  }
}
