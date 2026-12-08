import { execFile, spawn, type ChildProcess } from 'node:child_process';
import type { CaptureSelection } from '../../shared/capture';

export interface CapturedFrame {
  readonly bytes: Buffer;
  readonly mime: string;
  readonly width: number;
  readonly height: number;
}

interface DaemonHeader {
  readonly id?: string;
  readonly ok?: boolean;
  readonly width?: number;
  readonly height?: number;
  readonly mime?: string;
  readonly bytesLen?: number;
  readonly error?: string;
}

interface PendingDaemonCall {
  readonly id: string;
  readonly resolve: (value: { header: DaemonHeader; payload: Buffer }) => void;
  readonly reject: (error: Error) => void;
  readonly cleanup: () => void;
}

export class MacCaptureDaemon {
  private readonly helper: string;
  private proc: ChildProcess | undefined;
  private buffer: Buffer = Buffer.alloc(0);
  private pending: PendingDaemonCall | undefined;
  private queue: Promise<void> = Promise.resolve();
  private sequence = 0;
  private disposed = false;

  constructor(helper: string) {
    this.helper = helper;
  }

  private ensureProcess(): ChildProcess {
    if (this.proc && !this.proc.killed && this.proc.exitCode === null) return this.proc;
    this.buffer = Buffer.alloc(0);
    const proc = spawn(this.helper, ['--daemon'], { stdio: ['pipe', 'pipe', 'pipe'] });
    this.proc = proc;
    proc.stdin?.on('error', () => {});
    proc.stdout?.on('data', (chunk: Buffer) => this.onData(chunk));
    const fail = (message: string) => {
      if (this.proc === proc) this.proc = undefined;
      const current = this.pending;
      this.pending = undefined;
      if (current) {
        current.cleanup();
        current.reject(new Error(message));
      }
    };
    proc.on('error', () => fail('截屏辅助程序启动失败'));
    proc.on('exit', () => fail('截屏辅助程序意外退出'));
    proc.on('close', () => fail('截屏辅助程序意外退出'));
    return proc;
  }

  private onData(chunk: Buffer): void {
    this.buffer = this.buffer.length === 0 ? chunk : Buffer.concat([this.buffer, chunk]);
    while (this.buffer.length >= 4) {
      const headerLen = this.buffer.readUInt32BE(0);
      if (this.buffer.length < 4 + headerLen) return;
      let header: DaemonHeader;
      try {
        header = JSON.parse(this.buffer.subarray(4, 4 + headerLen).toString('utf8')) as DaemonHeader;
      } catch {
        this.restart('截屏数据解析失败');
        return;
      }
      const bytesLen = typeof header.bytesLen === 'number' && header.bytesLen >= 0 ? header.bytesLen : 0;
      const packetLen = 4 + headerLen + bytesLen;
      if (this.buffer.length < packetLen) return;
      const payload = Buffer.from(this.buffer.subarray(4 + headerLen, packetLen));
      this.buffer = this.buffer.subarray(packetLen);
      const current = this.pending;
      if (current && header.id === current.id) {
        this.pending = undefined;
        current.cleanup();
        current.resolve({ header, payload });
      }
    }
  }

  private restart(reason: string): void {
    const proc = this.proc;
    this.proc = undefined;
    this.buffer = Buffer.alloc(0);
    const current = this.pending;
    this.pending = undefined;
    if (current) {
      current.cleanup();
      current.reject(new Error(reason));
    }
    if (proc && !proc.killed) proc.kill();
  }

  private send(
    command: string,
    signal?: AbortSignal,
    timeoutMs = 15_000,
  ): Promise<{ header: DaemonHeader; payload: Buffer }> {
    if (this.disposed) return Promise.reject(new Error('截屏服务已关闭'));
    const run = async () => {
      signal?.throwIfAborted();
      const proc = this.ensureProcess();
      const id = String(++this.sequence);
      return await new Promise<{ header: DaemonHeader; payload: Buffer }>((resolve, reject) => {
        const timer = setTimeout(() => {
          this.restart('读取屏幕画面超时，请重试');
        }, timeoutMs);
        const onAbort = () => {
          if (this.pending?.id === id) {
            this.pending = undefined;
            cleanup();
            reject(new Error('截屏已取消'));
          }
        };
        const cleanup = () => {
          clearTimeout(timer);
          signal?.removeEventListener('abort', onAbort);
        };
        signal?.addEventListener('abort', onAbort, { once: true });
        this.pending = { id, resolve, reject, cleanup };
        const line = `${command.replace('__ID__', id)}\n`;
        proc.stdin?.write(line, (error) => {
          if (error && this.pending?.id === id) {
            this.pending = undefined;
            cleanup();
            reject(new Error('无法发送截屏指令'));
          }
        });
      });
    };
    const next = this.queue.then(run, run);
    this.queue = next.then(
      () => {},
      () => {},
    );
    return next;
  }

  warm(): Promise<void> {
    if (this.disposed) return Promise.resolve();
    return this.send('warm __ID__', undefined, 5_000).then(
      () => {},
      () => {},
    );
  }

  async captureFrame(displayId: number, excludedPid: number, signal?: AbortSignal): Promise<CapturedFrame> {
    const { header, payload } = await this.send(`frame __ID__ ${displayId} ${excludedPid}`, signal);
    if (!header.ok || !header.width || !header.height || !header.mime || payload.length === 0)
      throw new Error(header.error || '无法读取屏幕画面，请重新截屏');
    return { bytes: payload, mime: header.mime, width: header.width, height: header.height };
  }

  dispose(): void {
    this.disposed = true;
    this.restart('截屏服务已关闭');
  }
}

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

export function captureMacFrameOneShot(
  helper: string,
  displayId: number,
  excludedPid: number,
  signal?: AbortSignal,
): Promise<Buffer> {
  const args = ['--frame', String(displayId), String(excludedPid)];
  return new Promise((resolve, reject) => {
    execFile(
      helper,
      args,
      { encoding: 'buffer', timeout: 15_000, maxBuffer: 64 * 1024 * 1024, ...(signal ? { signal } : {}) },
      (error, stdout, stderr) => {
        if (error) reject(new Error(stderr.toString().trim() || '无法读取屏幕画面，请重新截屏'));
        else resolve(stdout);
      },
    );
  });
}
