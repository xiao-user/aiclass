import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/clock.dart';
import '../../design_system/design_system.dart';
import '../data/settings_providers.dart';
import '../domain/app_preferences.dart';
import '../domain/parent_settings.dart';

final soundPlayerProvider = Provider<SoundPlayer>((ref) {
  return const SilentSoundPlayer();
});

final hapticsDriverProvider = Provider<HapticsDriver>(
  (ref) => const SystemHaptics(),
);

final appFeedbackProvider = Provider<AppFeedback>((ref) {
  FeedbackSettings settingsOf(AppPreferences p, ParentSettings parent) =>
      FeedbackSettings(
        soundEnabled: p.soundEnabled && parent.soundAllowed,
        volume: p.soundVolume,
        hapticsEnabled: p.hapticsEnabled,
      );
  var settings = settingsOf(
    ref.read(preferencesProvider),
    ref.read(parentSettingsProvider),
  );
  ref.listen(
    preferencesProvider,
    (_, next) => settings = settingsOf(next, ref.read(parentSettingsProvider)),
  );
  ref.listen(
    parentSettingsProvider,
    (_, next) => settings = settingsOf(ref.read(preferencesProvider), next),
  );
  return AppFeedback(
    player: ref.watch(soundPlayerProvider),
    haptics: ref.watch(hapticsDriverProvider),
    settings: () => settings,
    now: ref.watch(clockProvider).now,
  );
});
