import 'app_sound.dart';

abstract interface class SoundPlayer {
  Future<void> play(AppSound sound, {required double volume});

  Future<void> dispose();
}

class SilentSoundPlayer implements SoundPlayer {
  const SilentSoundPlayer();

  @override
  Future<void> play(AppSound sound, {required double volume}) async {}

  @override
  Future<void> dispose() async {}
}
