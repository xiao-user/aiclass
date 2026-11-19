import 'package:audioplayers/audioplayers.dart';

import '../../core/logging/app_logger.dart';
import '../../design_system/design_system.dart';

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
        // The player may already be disposed during teardown.
      }
    }
  }
}
