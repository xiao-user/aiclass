import { autoUpdater } from 'electron-updater';
import type { RollingLogger } from './diagnostics';

const INITIAL_DELAY_MS = 20_000;
const CHECK_INTERVAL_MS = 4 * 60 * 60 * 1000;

export function resolveUpdateFeedUrl(options: {
  readonly explicitUrl?: string | undefined;
  readonly classroomOrigin?: string | undefined;
}): string | undefined {
  const direct = options.explicitUrl?.trim();
  if (direct && /^https?:\/\/.+/.test(direct)) return direct.endsWith('/') ? direct : `${direct}/`;
  const origin = options.classroomOrigin?.trim().replace(/\/+$/, '');
  if (origin && /^https?:\/\/.+/.test(origin)) return `${origin}/releases/board/`;
  return undefined;
}

export function startSilentAutoUpdater(options: {
  readonly enabled: boolean;
  readonly feedUrl?: string;
  readonly logger?: RollingLogger;
}): () => void {
  if (!options.enabled || !options.feedUrl) return () => {};
  const { logger, feedUrl } = options;

  autoUpdater.autoDownload = true;
  autoUpdater.autoInstallOnAppQuit = true;
  autoUpdater.allowDowngrade = false;
  autoUpdater.logger = {
    info: (message: unknown) => logger?.log('info', 'updater', { message: String(message) }),
    warn: (message: unknown) => logger?.log('warn', 'updater', { message: String(message) }),
    error: (message: unknown) => logger?.log('error', 'updater', { message: String(message) }),
    debug: () => {},
  };
  autoUpdater.setFeedURL({ provider: 'generic', url: feedUrl });

  const onAvailable = (info: { version?: string }) =>
    logger?.log('info', 'updater.available', { version: info.version ?? 'unknown' });
  const onDownloaded = (info: { version?: string }) =>
    logger?.log('info', 'updater.downloaded', { version: info.version ?? 'unknown' });
  const onError = (error: Error) => logger?.log('warn', 'updater.error', error);

  autoUpdater.on('update-available', onAvailable);
  autoUpdater.on('update-downloaded', onDownloaded);
  autoUpdater.on('error', onError);

  const check = () => {
    void autoUpdater.checkForUpdates().catch((error: unknown) => {
      logger?.log('warn', 'updater.check-failed', error);
    });
  };

  const initialTimer = setTimeout(check, INITIAL_DELAY_MS);
  initialTimer.unref();
  const intervalTimer = setInterval(check, CHECK_INTERVAL_MS);
  intervalTimer.unref();

  return () => {
    clearTimeout(initialTimer);
    clearInterval(intervalTimer);
    autoUpdater.removeListener('update-available', onAvailable);
    autoUpdater.removeListener('update-downloaded', onDownloaded);
    autoUpdater.removeListener('error', onError);
  };
}
