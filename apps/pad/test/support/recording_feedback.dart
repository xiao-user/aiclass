import 'package:aiclass_pad/design_system/design_system.dart';

class RecordingSoundPlayer implements SoundPlayer {
  final played = <(AppSound, double)>[];

  Object? failWith;

  @override
  Future<void> play(AppSound sound, {required double volume}) async {
    if (failWith != null) throw failWith!;
    played.add((sound, volume));
  }

  @override
  Future<void> dispose() async {}

  List<AppSound> get sounds => [for (final (sound, _) in played) sound];
}

class RecordingHaptics implements HapticsDriver {
  final performed = <AppHaptic>[];

  @override
  Future<void> perform(AppHaptic haptic) async => performed.add(haptic);
}

class RecordingFeedback {
  RecordingFeedback({this.settings = const FeedbackSettings(), DateTime? at})
    : _now = at ?? DateTime(2026, 10, 8, 16);

  final player = RecordingSoundPlayer();
  final haptics = RecordingHaptics();
  FeedbackSettings settings;
  DateTime _now;

  late final AppFeedback feedback = AppFeedback(
    player: player,
    haptics: haptics,
    settings: () => settings,
    now: () => _now,
  );

  void advance(Duration duration) => _now = _now.add(duration);

  void setTime(DateTime time) => _now = time;
}
