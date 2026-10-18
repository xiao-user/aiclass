import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/presentation/next_step.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

/// 诊断驱动推题（practice.md「针对上次的误解」）：7 天内讲题确认的误解，
/// 推荐最前面多一组按 `focusSkill`（细分知识点）选的题。
void main() {
  const diagnosis = '把八折用在了进价上';
  const skill = 'm7a-linear-eq-app.sales-profit';

  late AppDatabase database;
  late FakeClock clock;

  setUp(() async {
    database = await AppDatabase.inMemory();
    clock = FakeClock(DateTime(2026, 10, 18, 16));
  });

  tearDown(() => database.db.close());

  ProviderContainer open() {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        knowledgeCatalogProvider.overrideWith(
          (ref) async => loadKnowledgeCatalog(),
        ),
        initialProfileProvider.overrideWithValue(
          StudentProfile(
            id: 's1',
            nickname: '小明',
            grade: Grade.grade8,
            textbook: TextbookEdition.pep,
            createdAt: DateTime(2026, 9),
          ),
        ),
        clockProvider.overrideWithValue(clock),
        practiceRepositoryProvider.overrideWithValue(
          MockPracticeRepository(latency: Duration.zero),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> saveMistake(
    ProviderContainer container, {
    String? focusSkill = skill,
    String? text = diagnosis,
    Duration age = const Duration(days: 1),
    bool mastered = false,
  }) async {
    final now = clock.now();
    await container
        .read(mistakeRepositoryProvider)
        .save(
          MistakeEntry(
            id: 'm1',
            problem: const Problem(
              id: 'p1',
              stem: '某商店将进价为 80 元的商品按标价的八折出售，仍可获利 20%。',
              knowledgePointIds: ['m7a-linear-eq-app'],
            ),
            source: MistakeSource.tutor,
            knowledgePointIds: const ['m7a-linear-eq-app'],
            diagnosis: text,
            focusSkill: focusSkill,
            createdAt: now.subtract(age),
            masteredAt: mastered ? now : null,
            review: ReviewState(dueAt: now),
          ),
        );
  }

  test('7 天内未掌握的误解：推荐最前面多一组按细则选的题，理由写那句话', () async {
    final container = open();
    await saveMistake(container);

    final sets = await container.read(recommendationsProvider.future);
    final plan = sets.first;
    expect(plan.kind, PracticeSetKind.chapter);
    expect(plan.skill, skill);
    expect(plan.skillMatched, greaterThan(0));
    expect(plan.problems, isNotEmpty);
    expect(plan.reasons.first.code, ReasonCode.diagnosis);
    expect(plan.reasons.first.text, diagnosis);
    // 原来的推荐还在后面
    expect(
      sets.skip(1).any((s) => s.kind == PracticeSetKind.diagnostic),
      isTrue,
    );

    // 「下一步」主推的就是这一组
    final step = container.read(nextStepProvider);
    expect(step, isA<PlanStep>());
    expect((step as PlanStep).plan.skill, skill);
  });

  test('错题已掌握、或者超过 7 天：不再专门为它推题', () async {
    final mastered = open();
    await saveMistake(mastered, mastered: true);
    final first = await mastered.read(recommendationsProvider.future);
    expect(
      first.any((s) => s.reasons.first.code == ReasonCode.diagnosis),
      isFalse,
    );

    final stale = open();
    await saveMistake(stale, age: const Duration(days: 8));
    final second = await stale.read(recommendationsProvider.future);
    expect(
      second.any((s) => s.reasons.first.code == ReasonCode.diagnosis),
      isFalse,
    );
  });

  test('这一章的题库里没有题标着这个细则：退回原来的推荐，不假装针对', () async {
    final container = open();
    // work-problem 在这一章的模拟题库里没有标签
    await saveMistake(container, focusSkill: 'm7a-linear-eq-app.work-problem');

    final sets = await container.read(recommendationsProvider.future);
    expect(
      sets.any((s) => s.reasons.first.code == ReasonCode.diagnosis),
      isFalse,
    );
    expect(sets.first.skill, isNull);
  });

  test('没有那句误解（只有细则 id）：不推这一组', () async {
    final container = open();
    await saveMistake(container, text: null);

    final sets = await container.read(recommendationsProvider.future);
    expect(
      sets.any((s) => s.reasons.first.code == ReasonCode.diagnosis),
      isFalse,
    );
  });

  testWidgets('练习页的主推块：标题是这个细则，理由第一行是上次的误解', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    final now = h.container.read(clockProvider).now();
    await tester.runAsync(
      () => h.container
          .read(mistakeRepositoryProvider)
          .save(
            MistakeEntry(
              id: 'm1',
              problem: const Problem(
                id: 'p1',
                stem: '某商店将进价为 80 元的商品按标价的八折出售，仍可获利 20%。',
                knowledgePointIds: ['m7a-linear-eq-app'],
              ),
              source: MistakeSource.tutor,
              knowledgePointIds: const ['m7a-linear-eq-app'],
              diagnosis: diagnosis,
              focusSkill: skill,
              createdAt: now,
              review: ReviewState(dueAt: now),
            ),
          ),
    );
    h.container.invalidate(recommendationsProvider);
    h.go(AppRoutes.practice);
    await h.settle(30);

    expect(find.text('销售盈亏问题'), findsWidgets);
    expect(find.textContaining('上次讲题发现：$diagnosis'), findsOneWidget);
    await h.finish();
  });
}
