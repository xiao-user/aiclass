import { autoUpdater } from 'electron-updater';
import type { AppUpdateView } from '../shared/board-view';
import type { CommandResult } from '../shared/commands';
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

export interface BoardAutoUpdater {
  state(): AppUpdateView;
  onChange(listener: (state: AppUpdateView) => void): () => void;
  checkNow(): Promise<CommandResult>;
  installNow(): CommandResult;
  dispose(): void;
}

export function createBoardAutoUpdater(options: {
  readonly enabled: boolean;
  readonly feedUrl?: string | undefined;
  readonly logger?: RollingLogger | undefined;
}): BoardAutoUpdater {
  const supported = options.enabled && options.feedUrl !== undefined;
  let current: AppUpdateView = { supported, status: 'idle' };
  const listeners = new Set<(state: AppUpdateView) => void>();

  const emit = (next: AppUpdateView) => {
    current = next;
    for (const listener of listeners) listener(next);
  };

  if (!supported || !options.feedUrl) {
    return {
      state: () => current,
      onChange: (listener) => {
        listeners.add(listener);
        return () => listeners.delete(listener);
      },
      checkNow: () => Promise.resolve({ ok: false, error: '当前运行环境暂不支持自动检查更新' }),
      installNow: () => ({ ok: false, error: '当前没有可安装的新版本' }),
      dispose: () => listeners.clear(),
    };
  }

  const { logger, feedUrl } = options;
  let lastProgressAt = 0;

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

  const onChecking = () => {
    emit({ supported: true, status: 'checking' });
  };
  const onNotAvailable = () => {
    emit({ supported: true, status: 'latest' });
  };
  const onAvailable = (info: { version?: string }) => {
    logger?.log('info', 'updater.available', { version: info.version ?? 'unknown' });
    emit({
      supported: true,
      status: 'downloading',
      ...(info.version ? { version: info.version } : {}),
      progress: 0,
    });
  };
  const onProgress = (info: { percent?: number }) => {
    const now = Date.now();
    const pct = Math.max(0, Math.min(100, Math.round(info.percent ?? 0)));
    if (pct < 100 && now - lastProgressAt < 400 && current.progress === pct) return;
    lastProgressAt = now;
    emit({
      supported: true,
      status: 'downloading',
      ...(current.version ? { version: current.version } : {}),
      progress: pct,
    });
  };
  const onDownloaded = (info: { version?: string }) => {
    const version = info.version ?? current.version;
    logger?.log('info', 'updater.downloaded', { version: version ?? 'unknown' });
    emit({
      supported: true,
      status: 'downloaded',
      ...(version ? { version } : {}),
      progress: 100,
    });
  };
  const onError = (error: Error) => {
    logger?.log('warn', 'updater.error', error);
    emit({ supported: true, status: 'error', message: '暂无法连接更新服务' });
  };

  autoUpdater.on('checking-for-update', onChecking);
  autoUpdater.on('update-not-available', onNotAvailable);
  autoUpdater.on('update-available', onAvailable);
  autoUpdater.on('download-progress', onProgress);
  autoUpdater.on('update-downloaded', onDownloaded);
  autoUpdater.on('error', onError);

  const checkNow = async (): Promise<CommandResult> => {
    if (current.status === 'checking' || current.status === 'downloading') return { ok: true };
    if (current.status === 'downloaded') return { ok: true };
    emit({ supported: true, status: 'checking' });
    try {
      await autoUpdater.checkForUpdates();
      return { ok: true };
    } catch (error) {
      logger?.log('warn', 'updater.check-failed', error);
      emit({ supported: true, status: 'error', message: '暂无法连接更新服务' });
      return { ok: false, error: '暂无法连接更新服务，请检查网络后重试' };
    }
  };

  const installNow = (): CommandResult => {
    if (current.status !== 'downloaded') return { ok: false, error: '新版本尚未下载完成' };
    autoUpdater.quitAndInstall(false, true);
    return { ok: true };
  };

  const initialTimer = setTimeout(() => {
    void checkNow();
  }, INITIAL_DELAY_MS);
  initialTimer.unref();
  const intervalTimer = setInterval(() => {
    void checkNow();
  }, CHECK_INTERVAL_MS);
  intervalTimer.unref();

  return {
    state: () => current,
    onChange: (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    checkNow,
    installNow,
    dispose: () => {
      clearTimeout(initialTimer);
      clearInterval(intervalTimer);
      listeners.clear();
      autoUpdater.removeListener('checking-for-update', onChecking);
      autoUpdater.removeListener('update-not-available', onNotAvailable);
      autoUpdater.removeListener('update-available', onAvailable);
      autoUpdater.removeListener('download-progress', onProgress);
      autoUpdater.removeListener('update-downloaded', onDownloaded);
      autoUpdater.removeListener('error', onError);
    },
  };
}
