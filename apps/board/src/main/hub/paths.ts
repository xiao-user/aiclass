import { join } from 'node:path';
import { SecureJsonFile, type SecretBox } from './store/secure-file';

export interface HubPaths {
  readonly root: string;
}

export function identityFile(paths: HubPaths, box: SecretBox): SecureJsonFile<{ key: string; cert: string }> {
  return new SecureJsonFile(join(paths.root, 'identity.bin'), box);
}
