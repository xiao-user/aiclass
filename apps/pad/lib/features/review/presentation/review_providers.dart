import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../mistakes/mistakes.dart';
import '../domain/review_scheduler.dart';

const reviewQueueBuilder = ReviewQueueBuilder();

final todayReviewQueueProvider = Provider<List<MistakeEntry>>((ref) {
  final all = ref.watch(allMistakesProvider).value ?? const [];
  return reviewQueueBuilder.build(
    all,
    now: ref.watch(clockProvider).now(),
    stateOf: (e) => e.review,
    isActive: (e) => e.canReview,
    groupOf: (e) => e.primaryKnowledgePoint,
  );
});

final reviewForecastProvider = Provider<List<int>>((ref) {
  final all = ref.watch(allMistakesProvider).value ?? const [];
  return reviewQueueBuilder.forecast(
    all,
    now: ref.watch(clockProvider).now(),
    days: 7,
    stateOf: (e) => e.review,
    isActive: (e) => e.canReview,
  );
});

const secondsPerReviewItem = 50;
