import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../domain/review_scheduler.dart';
import '../domain/review_state.dart';
import 'review_providers.dart';

class ReviewSessionState {
  const ReviewSessionState({
    required this.queue,
    this.index = 0,
    this.revealed = false,
    this.explanationShown = false,
    this.promoted = 0,
    this.mastered = 0,
    this.finished = false,
  });

  final List<MistakeEntry> queue;
  final int index;
  final bool revealed;
  final bool explanationShown;
  final int promoted;
  final int mastered;
  final bool finished;

  MistakeEntry? get current => index < queue.length ? queue[index] : null;

  ReviewSessionState copyWith({
    int? index,
    bool? revealed,
    bool? explanationShown,
    int? promoted,
    int? mastered,
    bool? finished,
  }) => ReviewSessionState(
    queue: queue,
    index: index ?? this.index,
    revealed: revealed ?? this.revealed,
    explanationShown: explanationShown ?? this.explanationShown,
    promoted: promoted ?? this.promoted,
    mastered: mastered ?? this.mastered,
    finished: finished ?? this.finished,
  );
}

final reviewSessionProvider =
    AsyncNotifierProvider.autoDispose<
      ReviewSessionController,
      ReviewSessionState
    >(ReviewSessionController.new);

class ReviewSessionController extends AsyncNotifier<ReviewSessionState> {
  static const _scheduler = ReviewScheduler();
  DateTime? _startedAt;
  bool _busy = false;

  @override
  Future<ReviewSessionState> build() async {
    final clock = ref.read(clockProvider);
    final analytics = ref.read(analyticsProvider);
    final all = await ref.read(mistakeRepositoryProvider).getAll();
    final now = clock.now();
    _startedAt = now;
    final queue = reviewQueueBuilder.build(
      all,
      now: now,
      stateOf: (e) => e.review,
      isActive: (e) => e.canReview,
      groupOf: (e) => e.primaryKnowledgePoint,
    );
    analytics.track('review_start', {'due_count': queue.length});
    return ReviewSessionState(queue: queue, finished: queue.isEmpty);
  }

  void reveal() {
    final s = state.value;
    if (s != null) state = AsyncData(s.copyWith(revealed: true));
  }

  void recordExplanationHelp(String problemId) {
    final s = state.value;
    if (s == null || s.current?.problem.id != problemId || s.explanationShown) {
      return;
    }
    state = AsyncData(s.copyWith(explanationShown: true));
  }

  Future<void> answer(ReviewOutcome outcome) async {
    final s = state.value;
    final entry = s?.current;
    if (s == null || entry == null || !s.revealed || _busy) return;
    if (s.explanationShown && outcome == ReviewOutcome.independent) {
      outcome = ReviewOutcome.withHelp;
    }
    _busy = true;
    final learning = ref.read(learningServiceProvider.future);
    final mistakes = ref.read(mistakeRepositoryProvider);
    try {
      final now = ref.read(clockProvider).now();
      final analytics = ref.read(analyticsProvider);
      final result = _scheduler.apply(entry.review, outcome, now);
      final service = await learning;
      await service.record(
        PracticeRecord(
          id: 'review:${entry.id}:${result.state.history.length}',
          problemId: entry.problem.id,
          kpIds: entry.knowledgePointIds,
          outcome: switch (outcome) {
            ReviewOutcome.independent => PracticeOutcome.independent,
            ReviewOutcome.withHelp => PracticeOutcome.helped,
            ReviewOutcome.wrong => PracticeOutcome.wrong,
          },
          difficulty: 2,
          type: entry.problem.type,
          source: PracticeSource.review,
          evidenceKind: EvidenceKind.selfAssessment,
          at: now,
        ),
      );
      await mistakes.save(
        entry.copyWith(
          review: result.state,
          masteredAt: result.mastered ? now : entry.masteredAt,
        ),
      );
      analytics.track('review_item', {
        'result': outcome.name,
        'interval_days': _scheduler.intervals[entry.review.level],
      });

      final next = s.copyWith(
        index: s.index + 1,
        revealed: false,
        explanationShown: false,
        promoted: s.promoted + (result.promoted ? 1 : 0),
        mastered: s.mastered + (result.mastered ? 1 : 0),
        finished: s.index + 1 >= s.queue.length,
      );
      if (next.finished) {
        analytics.track('review_complete', {
          'count': next.queue.length,
          'promoted': next.promoted,
          'duration_s': now.difference(_startedAt ?? now).inSeconds,
        });
      }
      if (ref.mounted) state = AsyncData(next);
    } finally {
      _busy = false;
    }
  }
}
