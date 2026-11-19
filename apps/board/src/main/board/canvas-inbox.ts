import { randomUUID } from 'node:crypto';
import type { CanvasDelivery, CanvasImage } from '../../shared/canvas-inbox';
export class CanvasInbox {
  private scope = 'scratch';
  private readonly pending = new Map<string, CanvasDelivery>();
  sync(scope: string): void {
    if (this.scope === scope) return;
    this.scope = scope;
    this.pending.clear();
  }
  send(scope: string, image: CanvasImage): boolean {
    if (scope !== this.scope || this.pending.size >= 16) return false;
    const id = randomUUID();
    this.pending.set(id, { ...image, id, scope });
    return true;
  }
  read(scope: string): readonly CanvasDelivery[] {
    return scope === this.scope ? [...this.pending.values()] : [];
  }
  ack(scope: string, ids: readonly string[]): void {
    if (scope !== this.scope) return;
    for (const id of ids) this.pending.delete(id);
  }
}
