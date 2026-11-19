import type { SecretBox } from '../src/main/hub/store/secure-file';

export const plainSecretBox: SecretBox = {
  encrypt: (plain) => Promise.resolve(Buffer.from(plain, 'utf8')),
  decrypt: (data) => Promise.resolve({ result: data.toString('utf8'), shouldReEncrypt: false }),
};
