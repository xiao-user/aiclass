import { randomBytes, randomInt } from 'node:crypto';

export interface Random {
  bytes(length: number): Uint8Array;
  int(maxExclusive: number): number;
}

export const cryptoRandom: Random = {
  bytes: (length) => randomBytes(length),
  int: (maxExclusive) => randomInt(maxExclusive),
};

const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const ALNUM = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

export function ulid(now: number, random: Random = cryptoRandom): string {
  let time = '';
  let rest = Math.floor(now);
  for (let i = 0; i < 10; i += 1) {
    time = CROCKFORD[rest % 32]! + time;
    rest = Math.floor(rest / 32);
  }
  let tail = '';
  for (const byte of random.bytes(16)) tail += CROCKFORD[byte % 32];
  return time + tail;
}

export function token(random: Random = cryptoRandom, bytes = 18): string {
  return Buffer.from(random.bytes(bytes)).toString('base64url');
}

function alnum(length: number, random: Random): string {
  let out = '';
  for (let i = 0; i < length; i += 1) out += ALNUM[random.int(ALNUM.length)];
  return out;
}

export type IdKind = 'les' | 'itm' | 'stu' | 'set' | 'buz' | 'view' | 'scn' | 'pnd';

const LENGTHS: Readonly<Record<IdKind, number>> = {
  les: 16,
  itm: 10,
  stu: 10,
  set: 8,
  buz: 8,
  view: 8,
  scn: 8,
  pnd: 8,
};

export function newId(kind: IdKind, random: Random = cryptoRandom): string {
  return `${kind}_${alnum(LENGTHS[kind], random)}`;
}

export function uuid(random: Random = cryptoRandom): string {
  const b = Buffer.from(random.bytes(16));
  b[6] = (b[6]! & 0x0f) | 0x40;
  b[8] = (b[8]! & 0x3f) | 0x80;
  const hex = b.toString('hex');
  return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
}

export function seededRandom(seed: number): Random {
  let state = seed >>> 0 || 1;
  const nextByte = () => {
    state ^= state << 13;
    state ^= state >>> 17;
    state ^= state << 5;
    state >>>= 0;
    return state & 0xff;
  };
  return {
    bytes: (length) => Uint8Array.from({ length }, nextByte),
    int: (maxExclusive) => {
      const value = (nextByte() << 16) | (nextByte() << 8) | nextByte();
      return value % maxExclusive;
    },
  };
}
