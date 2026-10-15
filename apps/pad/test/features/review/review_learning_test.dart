import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/presentation/review_session_controller.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

void main() {
  testWidgets('未补齐答案不入队，自评只提交一次并进入共享学情活动', (tester) async {
    final now = DateTime(2026, 10, 13, 12);
    final h = AppHarness(tester);
    await h.start(overrides: [clockProvider.overrideWithValue(FakeClock(now))]);
    final repository = h.container.read(mistakeRepositoryProvider);
    await tester.runAsync(() async {
      for (final item in await repository.getAll()) {
        await repository.delete(item.id);
      }
      final pending = MistakeEntry(
        id: 'pending',
        problem: const Problem(id: 'pending-p', stem: '待补全'),
        source: MistakeSource.manual,
        knowledgePointIds: ['m7a-rational'],
        createdAt: now,
        review: ReviewState(dueAt: now),
      );
      await repository.save(pending);
      await repository.save(
        pending.copyWith(
          id: 'ready',
          problem: const Problem(id: 'ready-p', stem: '已补全'),
          finalAnswer: '5',
        ),
      );
    });
    await h.settle(10);
    expect(h.container.read(todayReviewQueueProvider).map((e) => e.id), [
      'ready',
    ]);
    final provider = reviewSessionProvider;
    final sub = h.container.listen(provider, (_, _) {});
    await h.settle(10);
    expect(h.container.read(provider).value, isNotNull);
    final controller = h.container.read(provider.notifier);
    await tester.runAsync(() => controller.answer(ReviewOutcome.independent));
    expect(h.container.read(provider).value!.index, 0, reason: '先揭开答案才可自评');
    controller.reveal();
    await tester.runAsync(
      () => Future.wait([
        controller.answer(ReviewOutcome.independent),
        controller.answer(ReviewOutcome.independent),
      ]),
    );
    expect(h.container.read(provider).value!.finished, isTrue);
    final saved = await tester.runAsync(() => repository.getById('ready'));
    expect(saved!.review.history, hasLength(1));
    final records = (await tester.runAsync(
      () => h.container.read(learningRepositoryProvider).recentRecords(),
    ))!;
    expect(
      records.where((r) => r.source == PracticeSource.review),
      hasLength(1),
    );
    expect(records.single.evidenceKind, EvidenceKind.selfAssessment);
    final evidence = await tester.runAsync(
      () async => (await (await h.container.read(
        learningServiceProvider.future,
      )).snapshot()).evidenceOf('m7a-rational'),
    );
    expect(evidence, 0);
    sub.close();
    await h.finish();
  });
}
