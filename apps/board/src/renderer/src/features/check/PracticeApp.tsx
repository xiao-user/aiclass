import { lazy, Suspense, useState } from 'react';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import type { BoardView, ItemView } from '../../../../shared/board-view';
import type { ArchivedLesson } from '../../../../shared/exercise-archive';
import { run } from '../../api';
import { WindowControls } from '../../design/WindowControls';
import { OpenStage, ResultActions, ResultStage } from './ItemStage';
import { TimerBadge } from '../tools/Tools';
import { PracticeLibrary } from '../prepared/PreparedApp';

const ExerciseStatistics = lazy(() => import('../report/ExerciseStatistics'));
const exerciseId = (item: ItemView) => item.setId ?? item.itemId;

export function PracticeApp({ view }: { readonly view: BoardView }) {
  const latest = view.lesson?.items.at(-1);
  const key = latest ? exerciseId(latest) : '';
  return <PracticeExercise key={key} view={view} />;
}

function PracticeExercise({ view }: { readonly view: BoardView }) {
  const lesson = view.lesson;
  const openItems = lesson?.items.filter((item) => item.status === 'open') ?? [];
  const collection = lesson && !lesson.ended && openItems.length ? { lesson, items: openItems } : null;
  const [page, setPage] = useState<'library' | 'progress' | 'statistics'>(collection ? 'progress' : 'library');
  const [archive, setArchive] = useState<ArchivedLesson | null>(null);
  const [reviewId, setReviewId] = useState<string>();
  const [collecting, setCollecting] = useState(false);
  const libraryRevision = view.practiceLibraryRevision ?? 0;
  const [lastRevision, setLastRevision] = useState(libraryRevision);
  if (libraryRevision !== lastRevision) {
    setLastRevision(libraryRevision);
    if (!collection) {
      setPage('library');
      setReviewId(undefined);
    }
  }
  const visible = view.window?.windows.find((window) => window.kind === 'practice')?.visible;
  const [wasVisible, setWasVisible] = useState(visible);
  if (visible !== wasVisible) {
    setWasVisible(visible);
    if (visible && collection) {
      setPage('progress');
      setArchive(null);
    }
  }
  const review =
    !collection && lesson && !lesson.ended
      ? lesson.items.find(
          (item) => item.itemId === reviewId && (item.status === 'closed' || item.status === 'revealed'),
        )
      : undefined;
  const reviewItems = review
    ? (lesson?.items.filter(
        (item) => exerciseId(item) === exerciseId(review) && (item.status === 'closed' || item.status === 'revealed'),
      ) ?? [])
    : [];
  const index = reviewItems.findIndex((item) => item.itemId === reviewId);
  const controls = <WindowControls view={view} />;
  const showStatistics = page === 'statistics' || !collection;

  if (!collection && page === 'library') {
    return (
      <PracticeLibrary
        view={view}
        onStatistics={(lesson) => {
          setArchive(lesson);
          setPage('statistics');
        }}
      />
    );
  }

  return (
    <>
      {showStatistics && (
        <Suspense
          fallback={
            <div className="app" role="status">
              正在读取统计…
            </div>
          }
        >
          <ExerciseStatistics
            key={collection ? 'live' : 'results'}
            hidden={!!review}
            controls={controls}
            archive={archive}
            onArchiveChange={setArchive}
            onReview={setReviewId}
            onProgress={collection ? () => setPage('progress') : undefined}
            onLibrary={collection ? undefined : () => setPage('library')}
          />
        </Suspense>
      )}
      {(review || (collection && !showStatistics)) && (
        <div className="app teaching-app practice-app">
          <header className="topbar">
            <h1 className="topbar-title grow">
              {review ? (review.exerciseTitle ?? '练习') : (collection?.items[0]?.exerciseTitle ?? '练习')}
            </h1>
            <Badge variant={review ? 'secondary' : 'default'}>{review ? '讲解' : '作答中'}</Badge>
          </header>
          <main className="stage">
            {review ? <ResultStage key={review.itemId} item={review} /> : collection && <OpenStage {...collection} />}
            {lesson && <TimerBadge lesson={lesson} snapshotTime={view.now} />}
          </main>
          <footer className="bottom-dock window-footer">
            <nav className="tools" aria-label={review ? '讲解操作' : '练习操作'}>
              {review ? (
                <>
                  <Button size="lg" variant="secondary" onClick={() => setReviewId(undefined)}>
                    返回统计
                  </Button>
                  {reviewItems.length > 1 && (
                    <>
                      <Button
                        size="lg"
                        variant="secondary"
                        disabled={index <= 0}
                        onClick={() => setReviewId(reviewItems[index - 1]?.itemId)}
                      >
                        上一题
                      </Button>
                      <Button
                        size="lg"
                        variant="secondary"
                        disabled={index >= reviewItems.length - 1}
                        onClick={() => setReviewId(reviewItems[index + 1]?.itemId)}
                      >
                        下一题
                      </Button>
                    </>
                  )}
                  <ResultActions key={review.itemId} item={review} />
                  <Button size="lg" variant="secondary" onClick={() => void run({ c: 'window.open', kind: 'canvas' })}>
                    画布
                  </Button>
                </>
              ) : (
                <>
                  {collection?.lesson.counts.joined === 0 && (
                    <Button
                      size="lg"
                      variant="secondary"
                      onClick={() => void run({ c: 'window.open', kind: 'classroom' })}
                    >
                      查看课堂
                    </Button>
                  )}
                  <Button size="lg" variant="secondary" onClick={() => setPage('statistics')}>
                    练习统计
                  </Button>
                  <Button
                    size="lg"
                    disabled={collecting}
                    onClick={() => {
                      setCollecting(true);
                      void run({ c: 'items.close' }).finally(() => setCollecting(false));
                    }}
                  >
                    收卷
                  </Button>
                </>
              )}
            </nav>
            {controls}
          </footer>
        </div>
      )}
    </>
  );
}
