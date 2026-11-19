import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { _electron as electron } from 'playwright-core';

async function main(): Promise<void> {
  const root = mkdtempSync(join(tmpdir(), 'aiclass-startup-'));
  const app = await electron.launch({
    args: ['.', `--user-data-dir=${join(root, 'browser')}`],
    cwd: resolve(import.meta.dirname, '..'),
    env: {
      ...process.env,
      AICLASS_HEADLESS: '1',
      AICLASS_DATA_DIR: join(root, 'hub'),
      AICLASS_HUB_HOST: '127.0.0.1',
      AICLASS_HUB_PORT: '0',
    },
  });
  const log: string[] = [];
  let forced = false;
  app.process().stderr?.on('data', (chunk: Buffer) => log.push(chunk.toString()));
  try {
    const page = await app.firstWindow();
    await page.waitForFunction(() => window.board !== undefined);
    await app.evaluate(({ BrowserWindow }) => {
      const toolbar = BrowserWindow.getAllWindows().find((window) => window.webContents.getURL().endsWith('#toolbar'))!;
      toolbar.emit('minimize');
    });
    const hidden = await page.evaluate(() => window.board.getView());
    if (hidden.window?.windows.find((window) => window.kind === 'toolbar')?.visible !== false)
      throw new Error('Toolbar was not minimized for activation test');
    await app.evaluate(({ app }) => app.emit('activate', {}, false));
    const restored = await page.evaluate(() => window.board.getView());
    if (!restored.window?.windows.find((window) => window.kind === 'toolbar')?.visible)
      throw new Error('Dock activation did not restore toolbar');

    await app.evaluate(async ({ app, BrowserWindow }) => {
      app.emit('before-quit', { preventDefault() {} });
      await new Promise((done) => setTimeout(done, 250));
      for (const window of BrowserWindow.getAllWindows()) window.emit('focus');
      await new Promise((done) => setTimeout(done, 250));
    });
    if (log.some((line) => /\[uncaught\]|\[unhandled rejection\]/.test(line)))
      throw new Error(`Shutdown callback failed: ${log.join('')}`);
  } finally {
    const watchdog = setTimeout(() => {
      forced = true;
      app.process().kill('SIGKILL');
    }, 10_000);
    try {
      await app.close();
    } finally {
      clearTimeout(watchdog);
      rmSync(root, { recursive: true, force: true });
    }
  }
  if (forced) throw new Error('Electron did not exit normally within 10 seconds');
  console.log('Dock activation, late shutdown callbacks and normal process exit: passed');
}

void main().catch((error: unknown) => {
  console.error(error);
  process.exitCode = 1;
});
