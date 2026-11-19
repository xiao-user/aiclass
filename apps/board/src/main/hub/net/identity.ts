import { createHash, X509Certificate } from 'node:crypto';
import { generate } from 'selfsigned';
import type { SecureJsonFile } from '../store/secure-file';

export interface TlsIdentity {
  readonly key: string;
  readonly cert: string;
  readonly fingerprint: string;
}

interface StoredIdentity {
  readonly key: string;
  readonly cert: string;
}

const VALID_YEARS = 5;
const RENEW_BEFORE_MS = 30 * 24 * 3600 * 1000;

export function fingerprintOf(certPem: string): string {
  return createHash('sha256').update(new X509Certificate(certPem).raw).digest('base64url');
}

export async function loadOrCreateIdentity(
  file: SecureJsonFile<StoredIdentity>,
  now: Date = new Date(),
): Promise<TlsIdentity> {
  const stored = await file.read();
  if (stored !== undefined) {
    const expires = Date.parse(new X509Certificate(stored.cert).validTo);
    if (expires - now.getTime() > RENEW_BEFORE_MS) return { ...stored, fingerprint: fingerprintOf(stored.cert) };
  }
  const notAfter = new Date(now);
  notAfter.setFullYear(notAfter.getFullYear() + VALID_YEARS);
  const pems = await generate([{ name: 'commonName', value: 'aiclass-board' }], {
    keyType: 'ec',
    curve: 'P-256',
    algorithm: 'sha256',
    notBeforeDate: now,
    notAfterDate: notAfter,
    extensions: [
      { name: 'basicConstraints', cA: false },
      { name: 'keyUsage', digitalSignature: true, keyEncipherment: true },
      { name: 'extKeyUsage', serverAuth: true },
    ],
  });
  const identity = { key: pems.private, cert: pems.cert };
  await file.write(identity);
  return { ...identity, fingerprint: fingerprintOf(identity.cert) };
}
