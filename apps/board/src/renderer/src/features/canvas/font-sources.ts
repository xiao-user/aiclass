export function stripRemoteSources(source: string, localOrigin?: string): string {
  const parts = source.split(/,\s*(?=url\()/);
  const local = parts.filter((part) => {
    const address = /^url\(\s*["']?(https?:[^"')\s]+)/i.exec(part.trim())?.[1];
    if (address === undefined) return true;
    try {
      return localOrigin !== undefined && new URL(address).origin === localOrigin;
    } catch {
      return false;
    }
  });
  return local.length > 0 && local.length < parts.length ? local.join(', ') : source;
}
