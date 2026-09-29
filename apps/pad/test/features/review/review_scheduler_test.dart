import 'package:aiclass_pad/features/review/domain/review_scheduler.dart';
import 'package:aiclass_pad/features/review/domain/review_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const scheduler = ReviewScheduler();
  final now = DateTime(2026, 9, 29, 21, 30);
  DateTime day(int offset) => DateTime(2026, 9, 29 + offset);

  group('ReviewScheduler', () {
    test('新错题：明天 0 点到期', () {
      expect(scheduler.initial(now).dueAt, day(1));
    });

    test('独立做对：进入下一级间隔', () {
      final result = scheduler.apply(
        scheduler.initial(now),
        ReviewOutcome.independent,
        now,
      );
      expect(result.state.level, 1);
      expect(result.state.dueAt, day(2));
      expect(result.promoted, isTrue);
      expect(result.state.history.single.outcome, ReviewOutcome.independent);
    });

    test('看了答案才会：停留在当前级别', () {
      final state = ReviewState(level: 2, dueAt: now);
      final result = scheduler.apply(state, ReviewOutcome.withHelp, now);
      expect(result.state.level, 2);
      expect(result.state.dueAt, day(4));
    });

    test('做错：回到 1 天', () {
      final state = ReviewState(level: 4, dueAt: now);
      final result = scheduler.apply(state, ReviewOutcome.wrong, now);
      expect(result.state.level, 0);
      expect(result.state.dueAt, day(1));
    });

    test('在 30 天这一级独立做对：掌握', () {
      final state = ReviewState(level: scheduler.lastLevel, dueAt: now);
      final result = scheduler.apply(state, ReviewOutcome.independent, now);
      expect(result.mastered, isTrue);
    });
  });

  group('ReviewQueueBuilder', () {
    ({String id, String group, ReviewState state, bool active}) item(
      String id,
      String group,
      DateTime due, {
      bool active = true,
    }) =>
        (id: id, group: group, state: ReviewState(dueAt: due), active: active);

    List<String> build(
      List<({String id, String group, ReviewState state, bool active})> items, {
      int limit = 12,
    }) => ReviewQueueBuilder(dailyLimit: limit)
        .build(
          items,
          now: now,
          stateOf: (i) => i.state,
          isActive: (i) => i.active,
          groupOf: (i) => i.group,
        )
        .map((i) => i.id)
        .toList();

    test('只选今天及以前到期、仍在复习中的题', () {
      final ids = build([
        item('overdue', 'g', day(-2)),
        item('today', 'g', day(0)),
        item('tomorrow', 'g', day(1)),
        item('mastered', 'g', day(-1), active: false),
      ]);
      expect(ids, ['overdue', 'today']);
    });

    test('超出每日上限的按到期先后顺延', () {
      final ids = build([
        item('c', 'g', day(0)),
        item('a', 'g', day(-3)),
        item('b', 'g', day(-1)),
      ], limit: 2);
      expect(ids, ['a', 'b']);
    });

    test('不同知识点交错排列', () {
      final ids = build([
        item('a1', 'A', day(-5)),
        item('a2', 'A', day(-4)),
        item('a3', 'A', day(-3)),
        item('b1', 'B', day(-2)),
        item('b2', 'B', day(-1)),
      ]);
      expect(ids, ['a1', 'b1', 'a2', 'b2', 'a3']);
    });

    test('未来 7 天的到期数量（过期的算在今天）', () {
      final counts = const ReviewQueueBuilder().forecast(
        [
          item('x', 'g', day(-1)),
          item('y', 'g', day(0)),
          item('z', 'g', day(3)),
        ],
        now: now,
        days: 7,
        stateOf: (i) => i.state,
        isActive: (i) => i.active,
      );
      expect(counts, [2, 0, 0, 1, 0, 0, 0]);
    });
  });
}
