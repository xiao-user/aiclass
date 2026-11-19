import { join } from 'node:path';
import { SecureJsonFile, type SecretBox } from '../hub/store/secure-file';
import { SerialQueue } from '../serial-queue';

export interface SystemTimerState {
  readonly endsAt: number | null;
  readonly label: string | null;
}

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
        (value.label === null || typeof value.label === 'string')
      ) {
        timer.value = value;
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
    return this.adopt({ endsAt: seconds === null ? null : this.clock() + seconds * 1000, label });
  }
  adopt(value: SystemTimerState): Promise<void> {
    return this.writes.run(async () => {
      await this.file.write(value);
      this.value = value;
      this.saved = true;
    });
  }
}
