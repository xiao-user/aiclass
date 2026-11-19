export class Throttle {
  private readonly task: () => Promise<void>;
  private readonly intervalMs: number;
  private readonly now: () => number;
  private timer: ReturnType<typeof setTimeout> | undefined;
  private last = Number.NEGATIVE_INFINITY;
  private running = false;
  private dirty = false;
  private disposed = false;

  constructor(task: () => Promise<void>, intervalMs: number, now: () => number = Date.now) {
    this.task = task;
    this.intervalMs = intervalMs;
    this.now = now;
  }

  schedule(): void {
    if (this.disposed) return;
    if (this.running || this.timer !== undefined) {
      this.dirty = true;
      return;
    }
    const wait = this.last + this.intervalMs - this.now();
    if (wait > 0) {
      this.timer = setTimeout(() => {
        this.timer = undefined;
        void this.fire();
      }, wait);
      return;
    }
    void this.fire();
  }

  private async fire(): Promise<void> {
    this.running = true;
    this.dirty = false;
    this.last = this.now();
    try {
      await this.task();
    } catch (error) {
      console.error('[projection]', error);
    } finally {
      this.running = false;
    }
    if (this.dirty) this.schedule();
  }

  dispose(): void {
    this.disposed = true;
    clearTimeout(this.timer);
    this.timer = undefined;
  }
}
