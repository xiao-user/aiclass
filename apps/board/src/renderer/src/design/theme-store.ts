export type ThemeMode = 'system' | 'light' | 'dark';
export type ResolvedTheme = Exclude<ThemeMode, 'system'>;
export const THEME_STORAGE_KEY = 'aiclass.theme.v1';

const system = window.matchMedia('(prefers-color-scheme: dark)');
const listeners = new Set<() => void>();
export const parseTheme = (value: unknown): ThemeMode => (value === 'light' || value === 'dark' ? value : 'system');

function readTheme(): ThemeMode {
  try {
    return parseTheme(localStorage.getItem(THEME_STORAGE_KEY));
  } catch {
    return 'system';
  }
}
function resolve(mode: ThemeMode): ResolvedTheme {
  return mode === 'system' ? (system.matches ? 'dark' : 'light') : mode;
}

let snapshot = { mode: readTheme(), resolved: 'light' as ResolvedTheme };
let backgroundQueued = false;

function resolveBackground(): string | undefined {
  const color = getComputedStyle(document.documentElement).getPropertyValue('--background').trim();
  if (!CSS.supports('color', color)) return undefined;
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 1;
  const context = canvas.getContext('2d', { colorSpace: 'srgb' });
  if (context === null) return undefined;
  context.fillStyle = color;
  context.fillRect(0, 0, 1, 1);
  const [red, green, blue, alpha] = context.getImageData(0, 0, 1, 1).data;
  if (alpha !== 255) return undefined;
  return `#${[red!, green!, blue!].map((value) => value.toString(16).padStart(2, '0')).join('')}`;
}

function syncBackground(attempt = 0): void {
  if (document.readyState !== 'complete') {
    setTimeout(() => syncBackground(attempt), 16);
    return;
  }
  const color = resolveBackground();
  if (color === undefined && attempt < 50) {
    setTimeout(() => syncBackground(attempt + 1), 16);
    return;
  }
  if (color !== undefined && typeof window.board?.setSurfaceBackground === 'function')
    void window.board.setSurfaceBackground(color).catch(() => undefined);
}

function queueBackgroundSync(): void {
  if (backgroundQueued) return;
  backgroundQueued = true;
  setTimeout(() => {
    backgroundQueued = false;
    syncBackground();
  }, 0);
}

function apply(mode: ThemeMode): void {
  const resolved = resolve(mode);
  const root = document.documentElement;
  root.classList.toggle('dark', resolved === 'dark');
  root.classList.toggle('light', resolved === 'light');
  root.dataset['themeMode'] = mode;
  queueBackgroundSync();
  if (snapshot.mode === mode && snapshot.resolved === resolved) return;
  snapshot = { mode, resolved };
  for (const listener of listeners) listener();
}

export function setTheme(mode: ThemeMode): void {
  try {
    localStorage.setItem(THEME_STORAGE_KEY, mode);
  } catch {
    // The theme still applies for this session if storage is unavailable.
  }
  apply(mode);
}
export const getTheme = () => snapshot;
export function subscribeTheme(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

const onSystemChange = () => apply(snapshot.mode);
const onStorage = (event: StorageEvent) => {
  if (event.key === THEME_STORAGE_KEY || event.key === null) apply(parseTheme(event.newValue));
};
const onLoad = () => syncBackground();
system.addEventListener('change', onSystemChange);
window.addEventListener('storage', onStorage);
window.addEventListener('load', onLoad);
apply(snapshot.mode);

if (import.meta.hot) {
  import.meta.hot.dispose(() => {
    system.removeEventListener('change', onSystemChange);
    window.removeEventListener('storage', onStorage);
    window.removeEventListener('load', onLoad);
    listeners.clear();
  });
}
