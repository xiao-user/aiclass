import 'package:flutter/widgets.dart';

import 'app_haptics.dart';
import 'app_sound.dart';
import 'quiet_hours.dart';
import 'sound_player.dart';

enum FeedbackEvent {
  press(sound: AppSound.tap, haptic: AppHaptic.light),

  tab(sound: AppSound.tap, haptic: AppHaptic.selection),

  select(sound: AppSound.select, haptic: AppHaptic.selection),

  correct(sound: AppSound.correct, haptic: AppHaptic.medium),

  wrong(sound: AppSound.wrong, haptic: AppHaptic.lightTwice),

  hint(sound: AppSound.hint),

  start(sound: AppSound.whoosh),

  complete(sound: AppSound.complete, haptic: AppHaptic.medium),

  mastery(sound: AppSound.mastery, haptic: AppHaptic.heavy);

  const FeedbackEvent({this.sound, this.haptic});

  final AppSound? sound;
  final AppHaptic? haptic;
}

enum SoundVolume {
  standard(0.8),
  light(0.45);

  const SoundVolume(this.level);

  final double level;
}

@immutable
class FeedbackSettings {
  const FeedbackSettings({
    this.soundEnabled = true,
    this.volume = SoundVolume.standard,
    this.hapticsEnabled = true,
  });

  final bool soundEnabled;
  final SoundVolume volume;
  final bool hapticsEnabled;
}

abstract interface class FeedbackSink {
  void fire(FeedbackEvent event);
}

class NoFeedback implements FeedbackSink {
  const NoFeedback();

  @override
  void fire(FeedbackEvent event) {}
}

class AppFeedback implements FeedbackSink {
  AppFeedback({
    required this.player,
    required this.haptics,
    required this.settings,
    required this.now,
    this.quietHours = const QuietHours(),
  });

  final SoundPlayer player;
  final HapticsDriver haptics;

  final FeedbackSettings Function() settings;
  final DateTime Function() now;
  final QuietHours quietHours;

  static const repeatGap = Duration(milliseconds: 80);
  static const overrideWindow = Duration(milliseconds: 400);

  final _lastPlayed = <AppSound, DateTime>{};
  AppSound? _latest;
  DateTime? _latestAt;

  @override
  void fire(FeedbackEvent event) {
    final config = settings();
    final time = now();
    final haptic = event.haptic;
    if (config.hapticsEnabled && haptic != null) {
      _safely(() => haptics.perform(haptic));
    }

    final sound = event.sound;
    if (sound == null || !config.soundEnabled || quietHours.contains(time)) {
      return;
    }
    final last = _lastPlayed[sound];
    if (last != null && time.difference(last) < repeatGap) return;

    final latest = _latest;
    final latestAt = _latestAt;
    if (latest != null &&
        latestAt != null &&
        latest.priority > sound.priority &&
        time.difference(latestAt) < overrideWindow) {
      return;
    }

    _lastPlayed[sound] = time;
    _latest = sound;
    _latestAt = time;
    _safely(() => player.play(sound, volume: config.volume.level));
  }

  void _safely(Future<void> Function() action) {
    action().catchError((Object _) {});
  }

  FeedbackSink get hapticsOnly => _HapticsOnlyFeedback(this);
}

class _HapticsOnlyFeedback implements FeedbackSink {
  const _HapticsOnlyFeedback(this._inner);

  final AppFeedback _inner;

  @override
  void fire(FeedbackEvent event) {
    final haptic = event.haptic;
    if (_inner.settings().hapticsEnabled && haptic != null) {
      _inner._safely(() => _inner.haptics.perform(haptic));
    }
  }
}

FeedbackSink hapticsOnlyFeedback(FeedbackSink sink) =>
    sink is AppFeedback ? sink.hapticsOnly : sink;

class AppFeedbackScope extends InheritedWidget {
  const AppFeedbackScope({super.key, required this.sink, required super.child});

  final FeedbackSink sink;

  static FeedbackSink of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppFeedbackScope>()?.sink ??
      const NoFeedback();

  @override
  bool updateShouldNotify(AppFeedbackScope old) => sink != old.sink;
}

extension AppFeedbackContext on BuildContext {
  FeedbackSink get feedback => AppFeedbackScope.of(this);
}
