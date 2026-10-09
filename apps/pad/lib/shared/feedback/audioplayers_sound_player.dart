import 'package:audioplayers/audioplayers.dart';

import '../../core/logging/app_logger.dart';
import '../../design_system/design_system.dart';

/// 用 `audioplayers` 播放 `assets/sounds/` 里的音效。
///
/// 每个音效一个播放器，第一次用到时才加载并留着：之后播放只是"回到开头再放"，延迟最低。
/// 音频会话用"环境音"类别：遵守静音开关，不打断别的 App 正在放的声音。
/// 任何失败（没有声音设备、资源缺失、测试环境没有插件）都只记一条日志，之后不再尝试。
class AudioplayersSoundPlayer implements SoundPlayer {
  AudioplayersSoundPlayer();

  final _log = AppLogger.get('sound');
  final _players = <AppSound, AudioPlayer>{};
  Future<void>? _configured;
  bool _broken = false;

  Future<void> _configure() =>
      _configured ??= AudioPlayer.global.setAudioContext(
        AudioContextConfig(
          respectSilence: true,
          focus: AudioContextConfigFocus.mixWithOthers,
        ).build(),
      );

  Future<AudioPlayer> _playerFor(AppSound sound) async {
    final existing = _players[sound];
    if (existing != null) return existing;
    await _configure();
    final player = AudioPlayer();
    _players[sound] = player;
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setPlayerMode(PlayerMode.lowLatency);
    await player.setSource(AssetSource(sound.asset));
    return player;
  }

  @override
  Future<void> play(AppSound sound, {required double volume}) async {
    if (_broken) return;
    try {
      final player = await _playerFor(sound);
      await player.setVolume(volume);
      await player.seek(Duration.zero);
      await player.resume();
    } on Object catch (error) {
      _broken = true;
      _log.warning('sound disabled: $error');
    }
  }

  @override
  Future<void> dispose() async {
    final players = _players.values.toList();
    _players.clear();
    for (final player in players) {
      try {
        await player.dispose();
      } on Object {
        // 退出时的失败不重要
      }
    }
  }
}
