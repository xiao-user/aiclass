import { useEffect, useState } from 'react';
import { Button } from '@/components/ui/button';
import { Popover, PopoverContent, PopoverTrigger } from '@/components/ui/popover';
import type { ArchiveIndex, ArchivedLesson } from '../../../../shared/exercise-archive';
import { board } from '../../api';

export function ExerciseHistory({
  lessonId,
  onSelect,
}: {
  readonly lessonId: string | undefined;
  readonly onSelect: (lesson: ArchivedLesson | null) => void;
}) {
  const [open, setOpen] = useState(false);
  const choose = (lesson: ArchivedLesson | null) => {
    onSelect(lesson);
    setOpen(false);
  };
  return (
    <Popover open={open} onOpenChange={setOpen}>
      <PopoverTrigger asChild>
        <Button size="lg" variant="secondary">
          {lessonId ? '历史练习' : '查看历史'}
        </Button>
      </PopoverTrigger>
      <PopoverContent className="exercise-picker dialog-surface" side="top" align="start" aria-label="练习历史">
        {lessonId && (
          <Button variant="secondary" onClick={() => choose(null)}>
            返回当前课堂
          </Button>
        )}
        <HistoryList lessonId={lessonId} onSelect={choose} />
      </PopoverContent>
    </Popover>
  );
}

const date = new Intl.DateTimeFormat('zh-CN', { dateStyle: 'short', timeStyle: 'short' });

function HistoryList({
  lessonId,
  onSelect,
}: {
  readonly lessonId: string | undefined;
  readonly onSelect: (lesson: ArchivedLesson) => void;
}) {
  const [index, setIndex] = useState<ArchiveIndex | null>(null);
  const [requested, setRequested] = useState<string>();
  const [error, setError] = useState<string>();
  useEffect(() => {
    let active = true;
    void board.archiveIndex(0).then(
      (page) => {
        if (active) setIndex(page);
      },
      () => {
        if (active) setError('练习历史暂时无法读取，请检查网关连接');
      },
    );
    return () => {
      active = false;
    };
  }, []);
  const load = async (id: string) => {
    setRequested(id);
    setError(undefined);
    try {
      onSelect(await board.archivedLesson(id));
    } catch {
      setError('这次练习暂时无法读取，请重试');
    } finally {
      setRequested(undefined);
    }
  };
  const more = async () => {
    if (!index) return;
    setRequested('more');
    setError(undefined);
    try {
      const page = await board.archiveIndex(index.lessons.length);
      setIndex({ lessons: [...index.lessons, ...page.lessons], more: page.more });
    } catch {
      setError('更多历史暂时无法读取，请重试');
    } finally {
      setRequested(undefined);
    }
  };
  return (
    <>
      {error && <p role="alert">{error}</p>}
      {!index && !error && <p role="status">正在读取历史…</p>}
      {index?.lessons.length === 0 && <p>暂无历史练习</p>}
      {index?.lessons.map((entry) => (
        <Button
          key={entry.lessonId}
          variant="secondary"
          aria-pressed={entry.lessonId === lessonId}
          aria-busy={requested === entry.lessonId}
          disabled={requested !== undefined}
          className="exercise-history-row"
          onClick={() => void load(entry.lessonId)}
        >
          <span className="truncate">{entry.title || entry.className || '课堂练习'}</span>
          <span>
            {date.format(entry.startedAt)} · {entry.exerciseCount} 次练习
          </span>
        </Button>
      ))}
      {index?.more && (
        <Button variant="secondary" disabled={requested !== undefined} onClick={() => void more()}>
          加载更多
        </Button>
      )}
    </>
  );
}
