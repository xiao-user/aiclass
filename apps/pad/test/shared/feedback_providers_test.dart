import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/parent_settings.dart';
import 'package:aiclass_pad/shared/feedback/feedback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';
import '../support/recording_feedback.dart';

/// 学生的音效开关 × 家长的音效总开关：两个都开才响；触感只看学生自己的。
void main() {
  late AppDatabase database;
  late FakeClock clock;
  late RecordingSoundPlayer player;
  late RecordingHaptics haptics;
  late ProviderContainer container;

  Future<void> open({
    AppPreferences prefs = const AppPreferences(),
    ParentSettings parent = const ParentSettings(),
  }) async {
    database = await AppDatabase.inMemory();
    clock = FakeClock(DateTime(2026, 10, 9, 16)); // 白天，不在安静时段
    player = RecordingSoundPlayer();
    haptics = RecordingHaptics();
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        clockProvider.overrideWithValue(clock),
        soundPlayerProvider.overrideWithValue(player),
        hapticsDriverProvider.overrideWithValue(haptics),
        initialPreferencesProvider.overrideWithValue(prefs),
        initialParentSettingsProvider.overrideWithValue(parent),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await database.db.close();
    });
  }

  /// 触发一次答对（声音 + 触感）。每次隔 1 秒，不触发"80 ms 内不重复"。
  void fireCorrect() {
    clock.advance(const Duration(seconds: 1));
    container.read(appFeedbackProvider).fire(FeedbackEvent.correct);
  }

  test('孩子开着、家长也允许：有声音，有触感', () async {
    await open();
    fireCorrect();
    expect(player.sounds, [AppSound.correct]);
    expect(haptics.performed, [AppHaptic.medium]);
  });

  test('家长关了音效：没有声音，触感照常', () async {
    await open(parent: const ParentSettings(soundAllowed: false));
    fireCorrect();
    expect(player.sounds, isEmpty);
    expect(haptics.performed, [AppHaptic.medium]);
  });

  test('孩子自己关了音效：没有声音（家长允许也一样）', () async {
    await open(prefs: const AppPreferences(soundEnabled: false));
    fireCorrect();
    expect(player.sounds, isEmpty);
    expect(haptics.performed, [AppHaptic.medium]);
  });

  test('触感只看孩子自己的开关，家长关音效不影响', () async {
    await open(
      prefs: const AppPreferences(hapticsEnabled: false),
      parent: const ParentSettings(soundAllowed: false),
    );
    fireCorrect();
    expect(player.sounds, isEmpty);
    expect(haptics.performed, isEmpty);
  });

  test('家长中途改了：下一次反馈就按新的来，开回去又有声音', () async {
    await open();
    fireCorrect();
    expect(player.sounds, hasLength(1));

    await container
        .read(parentSettingsProvider.notifier)
        .update((s) => s.copyWith(soundAllowed: false));
    fireCorrect();
    expect(player.sounds, hasLength(1), reason: '关了之后不再响');
    expect(haptics.performed, hasLength(2), reason: '触感照常');

    await container
        .read(parentSettingsProvider.notifier)
        .update((s) => s.copyWith(soundAllowed: true));
    fireCorrect();
    expect(player.sounds, hasLength(2));
  });

  test('孩子中途改了，家长的限制仍然管着', () async {
    await open(parent: const ParentSettings(soundAllowed: false));
    await container
        .read(preferencesProvider.notifier)
        .update((p) => p.copyWith(soundEnabled: true));
    fireCorrect();
    expect(player.sounds, isEmpty);
  });

  test('音量档照常传给播放器', () async {
    await open(prefs: const AppPreferences(soundVolume: SoundVolume.light));
    fireCorrect();
    expect(player.played.single.$2, SoundVolume.light.level);
  });

  test('家长设置里没有这一项的旧数据：默认允许', () {
    expect(ParentSettings.fromJson(const {}).soundAllowed, isTrue);
    expect(
      ParentSettings.fromJson(const {'soundAllowed': false}).soundAllowed,
      isFalse,
    );
  });
}
