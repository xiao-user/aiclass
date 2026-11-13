// 主进程的 IPC 入口只有这一个：先核对发送方，再交给处理函数。
// 参数来自渲染进程，一律当不可信数据，处理函数自己校验（安全清单第 17 条）。
import type { IpcMain } from 'electron';
import { isTrustedSender } from './security';

export function handleTrusted<Result>(
  ipcMain: Pick<IpcMain, 'handle'>,
  channel: string,
  allowedOrigins: readonly string[],
  handler: (args: readonly unknown[]) => Result | Promise<Result>,
): void {
  ipcMain.handle(channel, (event, ...args: unknown[]) => {
    if (!isTrustedSender(event.senderFrame, allowedOrigins)) {
      throw new Error(`拒绝来路不明的 IPC：${channel}`);
    }
    return handler(args);
  });
}
