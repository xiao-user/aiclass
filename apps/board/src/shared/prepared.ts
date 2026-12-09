import type { ItemDraftInput } from './commands';

export type PracticeModule = 'quiz' | 'interactive';
export const PRACTICE_SUBJECTS = ['数学', '语文', '英语', '物理', '化学'] as const;
export const DEFAULT_PRACTICE_SUBJECT = PRACTICE_SUBJECTS[0];

export function defaultDailyPracticeName(
  module: PracticeModule,
  subject: string = DEFAULT_PRACTICE_SUBJECT,
  date = new Date(),
): string {
  const prefix = `${date.getFullYear()}年${date.getMonth() + 1}月${date.getDate()}日`;
  const suffix = `${module === 'interactive' ? '互动答题' : '随堂测练'}快速加题`;
  const maxSubj = Math.max(0, 80 - prefix.length - suffix.length);
  const subj = (subject.trim() || DEFAULT_PRACTICE_SUBJECT).slice(0, maxSubj);
  return `${prefix}${subj}${suffix}`;
}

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
  readonly module?: PracticeModule;
  readonly subject?: string;
  readonly updatedAt: number;
  readonly revision: number;
}

export interface PreparedLibrary {
  readonly version: 2;
  readonly activeId: string;
  readonly folders: readonly PreparedFolder[];
}

export interface PreparedFolderSummary {
  readonly id: string;
  readonly name: string;
  readonly module?: PracticeModule;
  readonly subject?: string;
  readonly count: number;
  readonly updatedAt: number;
  readonly revision: number;
}

export interface PreparedIndex {
  readonly activeId: string;
  readonly folders: readonly PreparedFolderSummary[];
}

export function folderModule(folder: { readonly module?: PracticeModule } | undefined): PracticeModule {
  return folder?.module === 'interactive' ? 'interactive' : 'quiz';
}
