import { join } from 'node:path';
import type { SystemTimerState } from '../../shared/board-view';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { SerialQueue } from '../serial-queue';

export class SystemTimer {
  private readonly writes = new SerialQueue();
  private readonly file: SecureJsonFile<SystemTimerState>;
  private readonly clock: () => number;
  private value: SystemTimerState = { endsAt: null, label: null };
  private saved = false;

  private constructor(file: SecureJsonFile<SystemTimerState>, clock: () => number) {
    this.file = file;
    this.clock = clock;
  }

  static async open(dataDir: string, box: SecretBox, clock: () => number = Date.now): Promise<SystemTimer> {
    const file = new SecureJsonFile<SystemTimerState>(join(dataDir, 'timer.bin'), box);
    const timer = new SystemTimer(file, clock);
    try {
      const value = await file.read();
      if (
        value &&
        (value.endsAt === null || (Number.isSafeInteger(value.endsAt) && value.endsAt > 0)) &&
        (value.label === null || typeof value.label === 'string') &&
        (value.durationMs === undefined || (Number.isSafeInteger(value.durationMs) && value.durationMs > 0)) &&
        (value.pausedMs === undefined ||
          (value.endsAt === null && Number.isSafeInteger(value.pausedMs) && value.pausedMs > 0))
      ) {
        timer.value = timer.withDuration(value);
        timer.saved = true;
      }
    } catch (error) {
      console.warn('[system timer restore]', error);
    }
    return timer;
  }
  get state(): SystemTimerState {
    return this.value;
  }
  get hasSaved(): boolean {
    return this.saved;
  }
  remaining(): number | null {
    return this.value.endsAt === null ? null : Math.max(0, this.value.endsAt - this.clock());
  }
  set(seconds: number | null, label: string | null): Promise<void> {
    return this.writes.run(() => {
      if (seconds === null) return this.save({ endsAt: null, label });
      const durationMs = Math.max(1, Math.round(seconds * 1000));
      return this.save({ endsAt: this.clock() + durationMs, label, durationMs });
    });
  }
  pause(): Promise<void> {
    return this.writes.run(async () => {
      const pausedMs = this.remaining();
      if (pausedMs !== null && pausedMs > 0) await this.save({ ...this.value, endsAt: null, pausedMs });
    });
  }
  resume(): Promise<void> {
    return this.writes.run(async () => {
      const { pausedMs, ...state } = this.value;
      if (pausedMs !== undefined) await this.save({ ...state, endsAt: this.clock() + pausedMs });
    });
  }
  adopt(value: SystemTimerState): Promise<void> {
    return this.writes.run(() => this.save(this.withDuration(value)));
  }
  private withDuration(value: SystemTimerState): SystemTimerState {
    if (value.durationMs !== undefined || value.endsAt === null) return value;
    return { ...value, durationMs: Math.max(1, value.endsAt - this.clock()) };
  }
  private async save(value: SystemTimerState): Promise<void> {
    await this.file.write(value);
    this.value = value;
    this.saved = true;
  }
}
