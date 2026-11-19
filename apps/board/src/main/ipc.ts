import type { IpcMain, IpcMainInvokeEvent } from 'electron';
import { isTrustedSender } from './security';

export function handleTrusted<Result>(
  ipcMain: Pick<IpcMain, 'handle'>,
  channel: string,
  allowedOrigins: readonly string[],
  handler: (args: readonly unknown[], event: IpcMainInvokeEvent) => Result | Promise<Result>,
): void {
  ipcMain.handle(channel, (event, ...args: unknown[]) => {
    if (!isTrustedSender(event.senderFrame, allowedOrigins)) {
      throw new Error(`拒绝来路不明的 IPC：${channel}`);
    }
    return handler(args, event);
  });
}
