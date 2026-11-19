import { safeStorage } from 'electron';
import type { SecretBox } from '../hub/store/secure-file';

export async function electronSecretBox(): Promise<SecretBox> {
  if (!(await safeStorage.isAsyncEncryptionAvailable())) throw new Error('系统加密存储不可用');
  return {
    encrypt: (plain) => safeStorage.encryptStringAsync(plain),
    decrypt: (data) => safeStorage.decryptStringAsync(data),
  };
}
