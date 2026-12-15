import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';

interface GpuFallbackState {
  readonly softwareFallback?: boolean;
  readonly enabledAt?: number;
  readonly crashes?: readonly number[];
}

const CRASH_WINDOW_MS = 60_000;
const CRASH_THRESHOLD = 2;
const FALLBACK_TTL_MS = 30 * 24 * 60 * 60 * 1000;

function readState(filePath: string): GpuFallbackState {
  try {
    const raw = JSON.parse(readFileSync(filePath, 'utf8')) as unknown;
    if (typeof raw !== 'object' || raw === null) return {};
    const record = raw as Record<string, unknown>;
    return {
      ...(typeof record['softwareFallback'] === 'boolean' ? { softwareFallback: record['softwareFallback'] } : {}),
      ...(typeof record['enabledAt'] === 'number' && Number.isFinite(record['enabledAt'])
        ? { enabledAt: record['enabledAt'] }
        : {}),
      ...(Array.isArray(record['crashes'])
        ? { crashes: record['crashes'].filter((v): v is number => typeof v === 'number' && Number.isFinite(v)) }
        : {}),
    };
  } catch {
    return {};
  }
}

function writeState(filePath: string, state: GpuFallbackState): void {
  try {
    mkdirSync(dirname(filePath), { recursive: true });
    writeFileSync(filePath, JSON.stringify(state), 'utf8');
  } catch {
    return;
  }
}

export function shouldDisableHardwareAcceleration(filePath: string, now = Date.now()): boolean {
  const state = readState(filePath);
  if (state.softwareFallback !== true) return false;
  if (state.enabledAt !== undefined && now - state.enabledAt > FALLBACK_TTL_MS) {
    writeState(filePath, { softwareFallback: false, crashes: [] });
    return false;
  }
  return true;
}

export function recordGpuCrash(
  filePath: string,
  now = Date.now(),
): { readonly fallbackActivated: boolean; readonly recentCrashes: number } {
  const state = readState(filePath);
  const recent = [...(state.crashes ?? []).filter((ts) => now - ts <= CRASH_WINDOW_MS && ts <= now + 5_000), now];
  const activate = state.softwareFallback === true || recent.length >= CRASH_THRESHOLD;
  writeState(filePath, {
    softwareFallback: activate,
    ...(activate ? { enabledAt: state.enabledAt ?? now } : {}),
    crashes: recent.slice(-8),
  });
  return {
    fallbackActivated: activate && state.softwareFallback !== true,
    recentCrashes: recent.length,
  };
}
