import type { ItemKind } from '@aiclass/classroom-protocol';
import type { ItemStatus } from './board-view';

export type ResponseState = 'right' | 'wrong' | 'missing' | 'pending' | 'late' | 'voided' | 'unassigned';
export interface ResponseCounts {
  readonly right: number;
  readonly wrong: number;
  readonly missing: number;
  readonly pending: number;
  readonly late: number;
}
export interface ExerciseResponse {
  readonly itemId: string;
  readonly state: ResponseState;
  readonly answer: string | null;
  readonly elapsedMs: number | null;
}
export interface ExerciseQuestion extends ResponseCounts {
  readonly itemId: string;
  readonly position: number;
  readonly printedNumber?: number;
  readonly stem: string;
  readonly kind: ItemKind;
  readonly kp: readonly string[];
  readonly status: ItemStatus;
  readonly submitted: number;
  readonly expected: number;
  readonly rate: number | null;
}
export interface ExerciseStudent extends ResponseCounts {
  readonly id: string;
  readonly seat: string;
  readonly name: string;
  readonly assigned: boolean;
  readonly submitted: number;
  readonly total: number;
  readonly rate: number | null;
  readonly responses: readonly ExerciseResponse[];
}
export interface ExerciseStatistics extends ResponseCounts {
  readonly title?: string;
  readonly id: string;
  readonly number: number;
  readonly openedAt: number;
  readonly questions: readonly ExerciseQuestion[];
  readonly students: readonly ExerciseStudent[];
  readonly participants: number;
  readonly complete: number;
  readonly partial: number;
  readonly notSubmitted: number;
  readonly unassigned: number;
  readonly submitted: number;
  readonly rate: number | null;
}
