// 中枢的数据目录（正式环境是 Electron 的 userData/hub）：日志、名册、证书、文件都在这下面。
import { join } from 'node:path';
import { SecureJsonFile, type SecretBox } from './store/secure-file';

export interface HubPaths {
  readonly root: string;
}

export function identityFile(paths: HubPaths, box: SecretBox): SecureJsonFile<{ key: string; cert: string }> {
  return new SecureJsonFile(join(paths.root, 'identity.bin'), box);
}
