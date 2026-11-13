import type { BoardApi } from '../../shared/ipc-contract';

declare global {
  interface Window {
    readonly board: BoardApi;
  }
}

export {};
