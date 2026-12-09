import { networkInterfaces, type NetworkInterfaceInfo } from 'node:os';

export const DEFAULT_PORT = 47321;
export const JOIN_SCHEME = 'aiclass-room';

export interface JoinLink {
  readonly hosts: readonly string[];
  readonly port: number;
  readonly lessonId: string;
  readonly joinToken: string;
  readonly fingerprint: string;
}

export function buildJoinLink(link: JoinLink): string {
  const params = new URLSearchParams({
    v: '1',
    h: link.hosts.join(','),
    p: String(link.port),
    l: link.lessonId,
    t: link.joinToken,
    f: link.fingerprint,
  });
  return `${JOIN_SCHEME}://join?${params.toString()}`;
}

export function buildCloudJoinLink(origin: URL, lessonId: string, joinToken: string): string {
  const params = new URLSearchParams({ v: '2', o: origin.origin, l: lessonId, t: joinToken });
  return `${JOIN_SCHEME}://join?${params.toString()}`;
}

export function parseJoinLink(text: string): JoinLink | undefined {
  let url: URL;
  try {
    url = new URL(text);
  } catch {
    return undefined;
  }
  if (url.protocol !== `${JOIN_SCHEME}:` || url.host !== 'join' || url.searchParams.get('v') !== '1') return undefined;
  const hosts = (url.searchParams.get('h') ?? '').split(',').filter((host) => host !== '');
  const port = Number(url.searchParams.get('p'));
  const lessonId = url.searchParams.get('l') ?? '';
  const joinToken = url.searchParams.get('t') ?? '';
  const fingerprint = url.searchParams.get('f') ?? '';
  if (hosts.length === 0 || !Number.isInteger(port) || port <= 0 || port > 65535) return undefined;
  if (!/^les_[A-Za-z0-9]{12,32}$/.test(lessonId) || !/^[A-Za-z0-9_-]{22,64}$/.test(joinToken)) return undefined;
  if (!/^[A-Za-z0-9_-]{43}$/.test(fingerprint)) return undefined;
  return { hosts, port, lessonId, joinToken, fingerprint };
}

function isPrivate(address: string): boolean {
  const [a, b] = address.split('.').map(Number) as [number, number];
  return a === 10 || (a === 172 && b >= 16 && b <= 31) || (a === 192 && b === 168);
}

export function lanAddresses(interfaces: NodeJS.Dict<NetworkInterfaceInfo[]> = networkInterfaces()): string[] {
  const addresses = Object.values(interfaces)
    .flatMap((list) => list ?? [])
    .filter((info) => info.family === 'IPv4' && !info.internal && !info.address.startsWith('169.254.'))
    .map((info) => info.address);
  return [...new Set(addresses)].sort((x, y) => Number(isPrivate(y)) - Number(isPrivate(x)));
}
