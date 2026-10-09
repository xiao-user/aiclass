import 'app_sound.dart';

/// 播放音效的接口：外面一层，底下可以换播放器（鸿蒙适配时也只换实现）。
/// 页面不直接用播放器，只通过 [AppFeedback]。
abstract interface class SoundPlayer {
  /// [volume] 是 0～1。播放失败（没有声音设备、资源缺失）不抛异常，静悄悄地算了。
  Future<void> play(AppSound sound, {required double volume});

  Future<void> dispose();
}

/// 什么也不播（没有声音设备、测试里）。
class SilentSoundPlayer implements SoundPlayer {
  const SilentSoundPlayer();

  @override
  Future<void> play(AppSound sound, {required double volume}) async {}

  @override
  Future<void> dispose() async {}
}
