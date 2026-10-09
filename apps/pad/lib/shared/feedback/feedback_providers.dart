import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/clock.dart';
import '../../design_system/design_system.dart';
import '../data/settings_providers.dart';
import '../domain/app_preferences.dart';

/// 播放器。默认什么也不播（测试里没有声音设备和插件）；真正的播放器在启动时注入
/// （`bootstrap.dart` 里 override 成 [AudioplayersSoundPlayer]）。
final soundPlayerProvider = Provider<SoundPlayer>((ref) {
  return const SilentSoundPlayer();
});

final hapticsDriverProvider = Provider<HapticsDriver>(
  (ref) => const SystemHaptics(),
);

/// 声音和触感的出口：页面通过 `context.feedback` 触发，实际是它。
/// 设置（音效开关、音量、触感）改了，下一次触发就按新的来。
final appFeedbackProvider = Provider<AppFeedback>((ref) {
  FeedbackSettings settingsOf(AppPreferences p) => FeedbackSettings(
    soundEnabled: p.soundEnabled,
    volume: p.soundVolume,
    hapticsEnabled: p.hapticsEnabled,
  );
  var settings = settingsOf(ref.read(preferencesProvider));
  ref.listen(preferencesProvider, (_, next) => settings = settingsOf(next));
  return AppFeedback(
    player: ref.watch(soundPlayerProvider),
    haptics: ref.watch(hapticsDriverProvider),
    settings: () => settings,
    now: ref.watch(clockProvider).now,
  );
});
