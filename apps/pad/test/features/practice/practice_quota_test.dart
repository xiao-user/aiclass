import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_quota.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/parent_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';

void main() {
  group('PracticeQuota', () {
    test('不限（0）：永远没做满', () {
      expect(const PracticeQuota(limit: 0, done: 99).reached, isFalse);
      expect(const PracticeQuota(limit: 0, done: 0).unlimited, isTrue);
    });

    test('设了上限：做满（含超出）才算', () {
      expect(const PracticeQuota(limit: 3, done: 2).reached, isFalse);
      expect(const PracticeQuota(limit: 3, done: 3).reached, isTrue);
      expect(const PracticeQuota(limit: 3, done: 4).reached, isTrue);
    });
  });

  test('额度跟着家长设置和今天做完的组数变，隔天清零', () async {
    final database = await AppDatabase.inMemory();
    final clock = FakeClock(DateTime(2026, 10, 9, 10));
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        clockProvider.overrideWithValue(clock),
        initialParentSettingsProvider.overrideWithValue(
          const ParentSettings(dailySetLimit: 2),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.db.close();
    });
    PracticeQuota quota() => container.read(practiceQuotaProvider);

    await container.read(practiceDailyCountsProvider.future);
    expect((quota().limit, quota().done, quota().reached), (2, 0, false));

    final counter = container.read(practiceDailyCountsProvider.notifier);
    await counter.countSet();
    expect((quota().done, quota().reached), (1, false));
    await counter.countSet();
    expect((quota().done, quota().reached), (2, true));

    // 家长改成不限：马上不再受限
    await container
        .read(parentSettingsProvider.notifier)
        .update((p) => p.copyWith(dailySetLimit: 0));
    expect(quota().reached, isFalse);
    await container
        .read(parentSettingsProvider.notifier)
        .update((p) => p.copyWith(dailySetLimit: 2));
    expect(quota().reached, isTrue);

    // 隔天：今天的组数从 0 开始
    clock.value = DateTime(2026, 10, 10, 9);
    container.invalidate(practiceQuotaProvider);
    expect((quota().done, quota().reached), (0, false));
  });
}
