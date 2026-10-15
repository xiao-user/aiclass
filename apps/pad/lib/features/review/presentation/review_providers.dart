import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../../mistakes/mistakes.dart';
import '../domain/review_scheduler.dart';

const reviewQueueBuilder = ReviewQueueBuilder();

/// 今天要复习的题（已排序、限量、交错）。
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

/// 未来 7 天每天到期的题数。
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

/// 每道题的预计用时（秒），用于"约 N 分钟"。
const secondsPerReviewItem = 50;
