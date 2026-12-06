import type { ItemView } from './board-view';
import type { ExerciseStatistics } from './exercise-statistics';

export interface ArchiveSummary {
  readonly lessonId: string;
  readonly title: string | null;
  readonly className: string;
  readonly startedAt: number;
  readonly endedAt: number | null;
  readonly revision: number;
  readonly exerciseCount: number;
}

export interface ArchiveIndex {
  readonly lessons: readonly ArchiveSummary[];
  readonly more: boolean;
}

export interface ArchivedLesson {
  readonly lessonId: string;
  readonly exercises: readonly ExerciseStatistics[];
  readonly items: readonly ItemView[];
}
