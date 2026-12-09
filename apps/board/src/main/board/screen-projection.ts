import type { CommandResult } from '../../shared/commands';

export interface ScreenFrame {
  readonly bytes: Uint8Array;
  readonly width: number;
  readonly height: number;
}
interface ProjectionIO {
  lesson(): string | undefined;
  capture(displayId: number): Promise<ScreenFrame>;
  publish(frame: ScreenFrame, lessonId: string, signal: AbortSignal): CommandResult | Promise<CommandResult>;
  failed(message: string): void;
}
export class ScreenProjection {
  private generation = 0;
  private timer: ReturnType<typeof setTimeout> | undefined;
  private active: { lessonId: string; displayId: number; abort: AbortController } | undefined;
  private first: Promise<CommandResult> | undefined;
  private captureTail: Promise<void> = Promise.resolve();
  private readonly io: ProjectionIO;
  constructor(io: ProjectionIO) {
    this.io = io;
  }
  get displayId(): number | undefined {
    return this.active?.displayId;
  }
  stop(): void {
    this.generation++;
    this.active?.abort.abort();
    clearTimeout(this.timer);
    this.timer = undefined;
    this.active = undefined;
    this.first = undefined;
  }
  async start(displayId: number): Promise<CommandResult> {
    const lessonId = this.io.lesson();
    if (lessonId === undefined) return { ok: false, error: '先上课，再投到平板' };
    if (this.active?.displayId === displayId && this.active.lessonId === lessonId) return this.first ?? { ok: true };
    this.stop();
    const token = this.generation;
    const abort = new AbortController();
    this.active = { lessonId, displayId, abort };
    const valid = () => token === this.generation && this.io.lesson() === lessonId;
    const frame = async (): Promise<CommandResult> => {
      if (!valid()) {
        if (token === this.generation) this.stop();
        return { ok: false, error: '投屏已停止或课堂已切换' };
      }
      try {
        const capture = this.captureTail.then(() => {
          if (!valid()) throw new Error('投屏已停止');
          return this.io.capture(displayId);
        });
        this.captureTail = capture.then(
          () => {},
          () => {},
        );
        const image = await capture;
        if (!valid()) {
          if (token === this.generation) this.stop();
          return { ok: false, error: '投屏已停止或课堂已切换' };
        }
        const published = await this.io.publish(image, lessonId, abort.signal);
        if (!valid()) {
          if (token === this.generation) this.stop();
          return { ok: false, error: '投屏已停止或课堂已切换' };
        }
        if (!published.ok) throw new Error(published.error);
        this.timer = setTimeout(() => {
          void frame();
        }, 1000);
        this.timer.unref();
        return { ok: true };
      } catch (error) {
        if (!valid()) {
          if (token === this.generation) this.stop();
          return { ok: false, error: '投屏已停止或课堂已切换' };
        }
        const message = error instanceof Error ? error.message : '屏幕投送暂时中断，请重试';
        this.stop();
        this.io.failed(message);
        return { ok: false, error: message };
      }
    };
    this.first = frame();
    const started = await this.first;
    if (token === this.generation) this.first = undefined;
    return started;
  }
}
