// 测试里的"声音和触感"：不真的播放，只记下发生了什么。
import 'package:aiclass_pad/design_system/design_system.dart';

class RecordingSoundPlayer implements SoundPlayer {
  final played = <(AppSound, double)>[];

  /// 让播放失败，测试"声音坏了也不影响界面"。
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

/// 一套记录用的反馈：方便在测试里断言"答对时响了 correct、触了 medium"。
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
