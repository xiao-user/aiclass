// 别的地方要往画布上放的东西（学生的作答）：先放进这里，画布打开后取走。只在内存里，关了大屏端就没了。

export interface CanvasImage {
  readonly svg: string;
  readonly width: number;
  readonly height: number;
}

const pending: CanvasImage[] = [];

export function sendToCanvas(image: CanvasImage): void {
  pending.push(image);
}

export function takeCanvasInbox(): CanvasImage[] {
  return pending.splice(0, pending.length);
}
