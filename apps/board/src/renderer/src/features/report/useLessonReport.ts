import { useEffect, useState } from 'react';
import type { BoardView, LessonReport } from '../../../../shared/board-view';
import { board } from '../../api';

export function useLessonReport(view: BoardView | null) {
  const [attempt, setAttempt] = useState(0);
  const [loaded, setLoaded] = useState<{ lessonId: string; report: LessonReport | null; error: string | null } | null>(
    null,
  );
  const lessonId = view?.lesson?.lessonId ?? '';
  const revision = view?.lesson?.statisticsRevision ?? 0;
  const roster = view?.roster.students.map((student) => `${student.seat}:${student.name}`).join('|') ?? '';
  useEffect(() => {
    let current = true;
    void board.report().then(
      (report) => {
        if (current) setLoaded({ lessonId, report, error: null });
      },
      () => {
        if (current) setLoaded({ lessonId, report: null, error: '统计暂时无法读取，请重试' });
      },
    );
    return () => {
      current = false;
    };
  }, [lessonId, revision, roster, attempt]);
  const result = loaded?.lessonId === lessonId ? loaded : null;
  return {
    report: result?.report ?? null,
    error: result?.error ?? null,
    loading: result === null,
    retry: () => setAttempt((value) => value + 1),
  };
}
