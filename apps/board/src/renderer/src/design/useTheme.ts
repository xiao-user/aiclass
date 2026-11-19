import { useSyncExternalStore } from 'react';
import { getTheme, setTheme, subscribeTheme } from './theme-store';

export function useTheme() {
  return { ...useSyncExternalStore(subscribeTheme, getTheme), setTheme };
}
