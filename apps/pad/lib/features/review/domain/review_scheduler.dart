import 'review_state.dart';

/// 间隔复习调度，规则见 docs/product/features/review.md。纯函数，不依赖存储。
class ReviewScheduler {
  const ReviewScheduler({this.intervals = const [1, 2, 4, 7, 15, 30]});

  /// 间隔阶梯（天）。
  final List<int> intervals;

  int get lastLevel => intervals.length - 1;

  ReviewState initial(DateTime now) =>
      ReviewState(dueAt: _dayAfter(now, intervals.first));

  ReviewResult apply(ReviewState state, ReviewOutcome outcome, DateTime now) {
    final history = [
      ...state.history,
      ReviewRecord(at: now, outcome: outcome, level: state.level),
    ];
    switch (outcome) {
      case ReviewOutcome.independent:
        if (state.level >= lastLevel) {
          return ReviewResult(state.copyWith(history: history), mastered: true);
        }
        final level = state.level + 1;
        return ReviewResult(
          state.copyWith(
            level: level,
            dueAt: _dayAfter(now, intervals[level]),
            history: history,
          ),
          promoted: true,
        );
      case ReviewOutcome.withHelp:
        return ReviewResult(
          state.copyWith(
            dueAt: _dayAfter(now, intervals[state.level]),
            history: history,
          ),
        );
      case ReviewOutcome.wrong:
        return ReviewResult(
          state.copyWith(
            level: 0,
            dueAt: _dayAfter(now, intervals.first),
            history: history,
          ),
        );
    }
  }

  /// 按自然日计算：今天任何时间复习，下一次都在第 N 天的 0 点到期。
  static DateTime _dayAfter(DateTime now, int days) =>
      DateTime(now.year, now.month, now.day + days);
}

class ReviewResult {
  const ReviewResult(
    this.state, {
    this.mastered = false,
    this.promoted = false,
  });

  final ReviewState state;
  final bool mastered;
  final bool promoted;
}

/// 生成今天的复习队列：到期的题按到期时间排序、限制每日数量，再按知识点交错排列。
///
/// 用访问函数而不是具体类型，避免复习模块反向依赖错题本的数据结构。
class ReviewQueueBuilder {
  const ReviewQueueBuilder({this.dailyLimit = 12});

  final int dailyLimit;

  List<T> build<T>(
    Iterable<T> items, {
    required DateTime now,
    required ReviewState Function(T) stateOf,
    required bool Function(T) isActive,
    required String Function(T) groupOf,
  }) {
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    final due =
        items
            .where((i) => isActive(i) && stateOf(i).dueAt.isBefore(endOfToday))
            .toList()
          ..sort((a, b) => stateOf(a).dueAt.compareTo(stateOf(b).dueAt));
    return interleave(due.take(dailyLimit).toList(), groupOf);
  }

  /// 统计未来 [days] 天每天到期的数量（第 0 项是今天，包含已过期的）。
  List<int> forecast<T>(
    Iterable<T> items, {
    required DateTime now,
    required int days,
    required ReviewState Function(T) stateOf,
    required bool Function(T) isActive,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final counts = List<int>.filled(days, 0);
    for (final item in items.where(isActive)) {
      final due = stateOf(item).dueAt;
      final offset = DateTime(
        due.year,
        due.month,
        due.day,
      ).difference(today).inDays;
      final index = offset < 0 ? 0 : offset;
      if (index < days) counts[index]++;
    }
    return counts;
  }

  /// 交错练习：按分组轮流取，尽量避免同一知识点连续出现。
  static List<T> interleave<T>(List<T> items, String Function(T) groupOf) {
    final groups = <String, List<T>>{};
    for (final item in items) {
      groups.putIfAbsent(groupOf(item), () => []).add(item);
    }
    final queues = groups.values.toList();
    final result = <T>[];
    for (var round = 0; result.length < items.length; round++) {
      for (final queue in queues) {
        if (round < queue.length) result.add(queue[round]);
      }
    }
    return result;
  }
}
