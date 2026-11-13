// 用 Electron 的 safeStorage 加密名册、绑定、证书私钥（Windows 上是 DPAPI，A 的 P21）。
import { safeStorage } from 'electron';
import type { SecretBox } from '../hub/store/secure-file';

export function electronSecretBox(): SecretBox {
  if (!safeStorage.isEncryptionAvailable()) throw new Error('safeStorage 不可用：不能加密存名册');
  return {
    encrypt: (plain) => safeStorage.encryptString(plain),
    decrypt: (data) => safeStorage.decryptString(data),
  };
}
