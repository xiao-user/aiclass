import type { ItemDraftInput } from './commands';

export interface PreparedSet {
  readonly drafts: readonly ItemDraftInput[];
  readonly timerSeconds: number | null;
  readonly allowChange: boolean;
}

export const EMPTY_PREPARED: PreparedSet = { drafts: [], timerSeconds: null, allowChange: true };
export const MAX_PREPARED_ITEMS = 100;
export interface PreparedFolder extends PreparedSet {
  readonly id: string;
  readonly name: string;
  readonly updatedAt: number;
  readonly revision: number;
}
export interface PreparedLibrary {
  readonly version: 2;
  readonly activeId: string;
  readonly folders: readonly PreparedFolder[];
}
export interface PreparedIndex {
  readonly activeId: string;
  readonly folders: readonly {
    readonly id: string;
    readonly name: string;
    readonly count: number;
    readonly updatedAt: number;
    readonly revision: number;
  }[];
}
