import 'package:aiclass_pad/features/mistakes/domain/mistake_entry.dart';
import 'package:aiclass_pad/features/mistakes/domain/mistake_filter.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

/// 错题本筛选：状态块上的数量必须等于点了之后列表里的数量。
void main() {
  final now = DateTime(2026, 10, 27, 9);

  MistakeEntry entry(
    String id, {
    ErrorCause? cause,
    List<String> kps = const [],
    bool due = true,
    bool answered = true,
    bool mastered = false,
  }) => MistakeEntry(
    id: id,
    problem: Problem(id: id, stem: '题目 $id'),
    source: MistakeSource.manual,
    errorCause: cause,
    knowledgePointIds: kps,
    finalAnswer: answered ? '答案' : null,
    createdAt: DateTime(2026, 10, 2),
    masteredAt: mastered ? DateTime(2026, 10, 20) : null,
    review: ReviewState(
      dueAt: due ? DateTime(2026, 10, 27) : DateTime(2026, 11, 5),
    ),
  );

  final entries = [
    entry('a', cause: ErrorCause.method, kps: ['k1', 'k2']),
    entry('b', cause: ErrorCause.method, kps: ['k1'], due: false),
    entry('c', cause: ErrorCause.careless, kps: ['k2'], mastered: true),
    entry('d', cause: ErrorCause.concept, kps: ['k3'], answered: false),
    entry('e', kps: ['k1']),
    entry('f', mastered: true, due: false),
    entry('g', cause: ErrorCause.method),
  ];

  test('一遍扫出的三个数量，和分别用三个状态筛选的结果完全一致', () {
    for (final cause in [null, ...ErrorCause.values]) {
      for (final kp in [null, 'k1', 'k2', 'k3', 'none']) {
        final filter = MistakeFilter(cause: cause, knowledgePointId: kp);
        final counts = filter.statusCounts(entries, now);
        int apply(MistakeStatusFilter status) =>
            filter.copyWith(status: status).apply(entries, now).length;
        expect(counts.all, apply(MistakeStatusFilter.all), reason: '$filter');
        expect(counts.due, apply(MistakeStatusFilter.due), reason: '$filter');
        expect(
          counts.mastered,
          apply(MistakeStatusFilter.mastered),
          reason: '$filter',
        );
      }
    }
  });

  test('状态本身不影响数量：选了「待复习」，三个块上的数还是同一组', () {
    const base = MistakeFilter();
    final expected = base.statusCounts(entries, now);
    for (final status in MistakeStatusFilter.values) {
      expect(
        base.copyWith(status: status).statusCounts(entries, now),
        expected,
      );
    }
  });

  test('具体数字：全部 7、待复习 3、已掌握 2', () {
    final counts = const MistakeFilter().statusCounts(entries, now);
    expect(counts.all, 7);
    expect(counts.due, 3, reason: 'a、e、g 到期且已有答案');
    expect(counts.mastered, 2);
  });

  test('没有错题：全是 0', () {
    final counts = const MistakeFilter().statusCounts(const [], now);
    expect((counts.all, counts.due, counts.mastered), (0, 0, 0));
  });
}
