// 人工构造的六状态视觉夹具；不是学生数据，不经作答流程写入生产库。
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/review/review.dart';

class GraphFixtureClock extends Clock {
  const GraphFixtureClock();
  @override
  DateTime now() => DateTime(2026, 10, 22);
}

List<KpMastery> graphMasteryFixture() {
  final now = const GraphFixtureClock().now();
  final earlier = now.subtract(const Duration(hours: 1));
  return [
    KpMastery(kpId: 'm7a-rational', theta: -.4, n: 4, lastAt: now),
    KpMastery(
      kpId: 'm7a-rational-ops',
      theta: -.8,
      n: 4,
      lastAt: earlier,
      recent: [false, false],
    ),
    KpMastery(kpId: 'm7a-algebraic-expr', theta: 2, n: 5, lastAt: earlier),
    KpMastery(
      kpId: 'm7a-linear-eq',
      theta: 2,
      n: 5,
      lastAt: earlier,
      masteredAt: now,
    ),
    KpMastery(
      kpId: 'm7a-linear-eq-app',
      theta: 2,
      n: 5,
      lastAt: earlier,
      review: ReviewState(dueAt: now),
    ),
  ];
}
