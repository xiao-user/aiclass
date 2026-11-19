export function assertCapturePlatform(platform: string, systemVersion: string): void {
  if (platform === 'darwin') return;
  if (platform !== 'win32') throw new Error('当前区域截图支持 macOS 和 Windows');
  const version = /^(\d+)\.(\d+)\.(\d+)(?:\.\d+)?$/.exec(systemVersion);
  const major = Number(version?.[1]);
  const build = Number(version?.[3]);
  if (!version || major < 10 || (major === 10 && build < 19041))
    throw new Error('无闪烁截图需要 Windows 10 2004 或更高版本（含 Windows 11），请更新系统');
}
