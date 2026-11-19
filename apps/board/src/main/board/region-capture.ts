import { execFile } from 'node:child_process';
import type { CaptureSelection } from '../../shared/capture';

export function requestRegionCaptureAccess(helper: string): Promise<boolean> {
  return new Promise((resolve, reject) => {
    execFile(helper, ['--request-access'], { encoding: 'utf8', timeout: 120_000 }, (error, stdout, stderr) => {
      if (error) reject(new Error(stderr.trim() || '无法检查截图权限，请重试'));
      else if (stdout.trim() === 'granted') resolve(true);
      else if (stdout.trim() === 'denied') resolve(false);
      else reject(new Error('无法读取截图权限状态，请重试'));
    });
  });
}

export function captureRegion(
  helper: string,
  displayId: number,
  excludedPid: number,
  region: CaptureSelection,
  signal?: AbortSignal,
): Promise<Buffer> {
  const args = [displayId, excludedPid, region.x, region.y, region.width, region.height].map(String);
  return new Promise((resolve, reject) => {
    execFile(
      helper,
      args,
      { encoding: 'buffer', timeout: 15_000, maxBuffer: 32 * 1024 * 1024, ...(signal ? { signal } : {}) },
      (error, stdout, stderr) => {
        if (error) reject(new Error(stderr.toString().trim() || '无法读取选区，请重新截屏'));
        else resolve(stdout);
      },
    );
  });
}
