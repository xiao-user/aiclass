import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_daily_counts.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/features/practice/domain/practice_session.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

import '../../helpers.dart';

void main() {
  group('PracticeDailyCounts', () {
    test('同一天累加，换了一天从 0 开始', () {
      var counts = const PracticeDailyCounts();
      counts = counts.countReroll('2026-10-03').countReroll('2026-10-03');
      counts = counts.countSet('2026-10-03');
      expect((counts.day, counts.rerolls, counts.sets), ('2026-10-03', 2, 1));

      counts = counts.countSet('2026-10-04');
      expect((counts.day, counts.rerolls, counts.sets), ('2026-10-04', 0, 1));
    });

    test('forDay 只认当天的数，不改原来的', () {
      const counts = PracticeDailyCounts(
        day: '2026-10-03',
        rerolls: 4,
        sets: 2,
      );
      expect(counts.forDay('2026-10-03'), counts);
      expect(
        counts.forDay('2026-10-04'),
        const PracticeDailyCounts(day: '2026-10-04'),
      );
      expect(counts.rerolls, 4);
    });

    test('JSON 往返；缺字段按 0', () {
      const counts = PracticeDailyCounts(
        day: '2026-10-03',
        rerolls: 3,
        sets: 2,
      );
      expect(PracticeDailyCounts.fromJson(counts.toJson()), counts);
      expect(
        PracticeDailyCounts.fromJson({'day': '2026-10-03'}),
        const PracticeDailyCounts(day: '2026-10-03'),
      );
    });
  });

  // 「重新打开 App」= 扔掉旧的 ProviderContainer，用同一个本地数据库再开一个
  group('计数存在本地', () {
    late AppDatabase database;
    late FakeClock clock;
    late MockPracticeRepository repository;
    final containers = <ProviderContainer>[];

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
          practiceRepositoryProvider.overrideWithValue(repository),
        ],
      );
      containers.add(container);
      // 正式环境里页面一直在监听流程控制器
      container.listen(practiceFlowProvider, (_, _) {});
      return container;
    }

    /// 关掉当前的容器，用同一个数据库开一个新的。
    Future<ProviderContainer> reopen(ProviderContainer old) async {
      old.dispose();
      containers.remove(old);
      return open();
    }

    setUp(() async {
      database = await AppDatabase.inMemory();
      clock = FakeClock(DateTime(2026, 10, 3, 16));
      repository = MockPracticeRepository(latency: Duration.zero);
    });

    tearDown(() async {
      for (final c in containers) {
        c.dispose();
      }
      containers.clear();
      await database.db.close();
    });

    Future<void> recordWeakEvidence(ProviderContainer container) async {
      final service = await container.read(learningServiceProvider.future);
      for (final (i, kp) in ['m7a-rational', 'm8a-triangle'].indexed) {
        await service.record(
          PracticeRecord(
            id: 'r$i',
            problemId: 'earlier-$i',
            kpIds: [kp],
            outcome: PracticeOutcome.wrong,
            difficulty: 2,
            type: ProblemType.fill,
            source: PracticeSource.recommend,
            at: clock.now(),
          ),
        );
      }
    }

    /// 取一组题，全部跳过，做完这一组。
    Future<PracticeResult> finishOneSet(ProviderContainer container) async {
      final plan = (await repository.recommend(
        const RecommendQuery(grade: Grade.grade8),
      )).single;
      final flow = container.read(practiceFlowProvider.notifier);
      await flow.start(plan);
      for (var i = 0; i < plan.size; i++) {
        await flow.skip();
      }
      final result = (container.read(practiceFlowProvider) as FlowDone).result;
      flow.dismissResult();
      return result;
    }

    PracticeDailyCounts counts(ProviderContainer c) =>
        c.read(practiceDailyCountsProvider).requireValue;

    test('数过的次数写进了本地设置', () async {
      final container = open();
      await container.read(practiceDailyCountsProvider.future);
      await container.read(practiceDailyCountsProvider.notifier).countReroll();
      await container.read(practiceDailyCountsProvider.notifier).countSet();

      final saved = await AppDatabase.settings
          .record('practice_daily')
          .get(database.db);
      expect(saved, {'day': '2026-10-03', 'rerolls': 1, 'sets': 1});
    });

    test('重新打开 App 还在，隔天从 0 开始', () async {
      var container = open();
      await container.read(practiceDailyCountsProvider.future);
      await container.read(practiceDailyCountsProvider.notifier).countReroll();
      await container.read(practiceDailyCountsProvider.notifier).countReroll();

      container = await reopen(container);
      await container.read(practiceDailyCountsProvider.future);
      expect(counts(container).forDay('2026-10-03').rerolls, 2);

      clock.value = DateTime(2026, 10, 4, 8);
      container = await reopen(container);
      final next = await container
          .read(practiceDailyCountsProvider.notifier)
          .countReroll();
      expect((next.day, next.rerolls), ('2026-10-04', 1));
    });

    test('连着数两下也不会漏（两个地方同时在数）', () async {
      final container = open();
      await container.read(practiceDailyCountsProvider.future);
      final counter = container.read(practiceDailyCountsProvider.notifier);
      await Future.wait([counter.countReroll(), counter.countSet()]);

      final saved = await AppDatabase.settings
          .record('practice_daily')
          .get(database.db);
      expect(saved, {'day': '2026-10-03', 'rerolls': 1, 'sets': 1});
    });

    test('读不懂的旧数据：当作还没数过，不卡住练习', () async {
      await AppDatabase.settings.record('practice_daily').put(database.db, {
        'day': '2026-10-03',
        'rerolls': 'oops',
      });
      final container = open();
      final loaded = await container.read(practiceDailyCountsProvider.future);
      expect(loaded, const PracticeDailyCounts());
      final next = await container
          .read(practiceDailyCountsProvider.notifier)
          .countReroll();
      expect(next.rerolls, 1);
    });

    test('「换一组」每天最多 5 次，重新打开 App 也一样，隔天恢复', () async {
      var container = open();
      await container.read(recommendationsProvider.future);
      var controller = container.read(recommendationsProvider.notifier);
      expect(controller.canReroll(clock.now()), isTrue);
      for (var i = 0; i < RecommendationController.maxRerollsPerDay; i++) {
        expect(
          controller.canReroll(clock.now()),
          isTrue,
          reason: '第 ${i + 1} 次',
        );
        await controller.reroll();
      }
      expect(controller.canReroll(clock.now()), isFalse);
      await controller.reroll(); // 超出的不再数
      expect(
        counts(container).rerolls,
        RecommendationController.maxRerollsPerDay,
      );

      // 退出再打开：还是不能换
      container = await reopen(container);
      await container.read(recommendationsProvider.future);
      controller = container.read(recommendationsProvider.notifier);
      expect(controller.canReroll(clock.now()), isFalse);

      // 第二天又可以换了
      clock.value = DateTime(2026, 10, 4, 9);
      container = await reopen(container);
      await container.read(recommendationsProvider.future);
      controller = container.read(recommendationsProvider.notifier);
      expect(controller.canReroll(clock.now()), isTrue);
    });

    test('重新打开 App 后，推荐的还是上次换出来的那一组', () async {
      var container = open();
      await recordWeakEvidence(container);
      final first = await container.read(recommendationsProvider.future);
      await container.read(recommendationsProvider.notifier).reroll();
      final rerolled = await container.read(recommendationsProvider.future);
      expect(rerolled.first.focusKp, isNot(first.first.focusKp));

      container = await reopen(container);
      final reopened = await container.read(recommendationsProvider.future);
      expect(reopened.first.focusKp, rerolled.first.focusKp);

      // 隔天重新从第一组开始推
      clock.value = DateTime(2026, 10, 4, 9);
      container = await reopen(container);
      final nextDay = await container.read(recommendationsProvider.future);
      expect(nextDay.first.focusKp, first.first.focusKp);
    });

    test('做完第 3 组提醒休息：中间退出 App 也接着数，隔天重新数', () async {
      var container = open();
      final first = await finishOneSet(container);
      expect(first.setsToday, 1);
      expect(first.shouldRest, isFalse);

      container = await reopen(container);
      final second = await finishOneSet(container);
      expect(second.setsToday, 2);
      expect(second.shouldRest, isFalse);

      container = await reopen(container);
      final third = await finishOneSet(container);
      expect(third.setsToday, 3);
      expect(third.shouldRest, isTrue);

      clock.value = DateTime(2026, 10, 4, 9);
      container = await reopen(container);
      final nextDay = await finishOneSet(container);
      expect(nextDay.setsToday, 1);
      expect(nextDay.shouldRest, isFalse);
    });

    test('「换一组」和「做完一组」互不影响对方的数', () async {
      final container = open();
      await container.read(recommendationsProvider.future);
      await container.read(recommendationsProvider.notifier).reroll();
      await finishOneSet(container);
      await container.read(recommendationsProvider.notifier).reroll();

      expect(counts(container).rerolls, 2);
      expect(counts(container).sets, 1);
    });
  });
}
