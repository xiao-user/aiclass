export function supportsWindowsCaptureExclusion(systemVersion: string): boolean {
  const version = /^(\d+)\.(\d+)\.(\d+)(?:\.\d+)?$/.exec(systemVersion);
  if (!version) return false;
  const major = Number(version[1]);
  const build = Number(version[3]);
  return major > 10 || (major === 10 && build >= 19041);
}

export function assertCapturePlatform(platform: string, systemVersion: string): void {
  if (platform === 'darwin') return;
  if (platform !== 'win32') throw new Error('当前区域截图支持 macOS 和 Windows');
  const version = /^(\d+)\.(\d+)\.(\d+)(?:\.\d+)?$/.exec(systemVersion);
  const major = Number(version?.[1]);
  if (!version || major < 10) throw new Error('区域截图需要 Windows 10 或 Windows 11');
}
