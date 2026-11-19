import 'dart:async';
import 'dart:math' as math;

import '../../../core/platform/speech_engine.dart';
import '../domain/explain_playback.dart';
import '../domain/explain_speech.dart';

class ExplainNarrator {
  ExplainNarrator(
    this._engine, {
    required this.onProgress,
    required this.onFailed,
  });

  final SpeechEngine _engine;

  final void Function(Narration narration) onProgress;

  final void Function() onFailed;

  static const startLimit = Duration(seconds: 4);

  static Duration silenceLimit(String text, double speed) => Duration(
    milliseconds:
        (text.length / (2 * math.max(speed, 0.5)) * 1000).round() + 4000,
  );

  StreamSubscription<SpeechEvent>? _subscription;
  Timer? _watchdog;
  Narration? _narration;

  bool _tracking = false;

  bool get tracking => _tracking;

  int? get speaking => _subscription == null ? null : _narration?.beat;

  Narration? get narration => _narration;

  void speak(int beat, String say, {required int from, required double speed}) {
    _cancel(stopEngine: false);
    final spoken = SpokenText.of(say);
    final start = spoken.indexOf(from);
    final text = spoken.text.substring(start);
    final length = say.runes.length;
    var narration = Narration(beat: beat, spoken: from, tracking: _tracking);
    _narration = narration;
    if (text.trim().isEmpty) {
      _narration = narration.copyWith(spoken: length, done: true);
      onProgress(_narration!);
      return;
    }
    _arm(startLimit);
    _subscription = _engine.speak(text, rate: speed).listen((event) {
      switch (event) {
        case SpeechStarted():
          _arm(silenceLimit(text, speed));
          onProgress(narration);
        case SpeechProgress(:final end):
          _tracking = true;
          _arm(silenceLimit(text, speed));
          narration = narration.copyWith(
            spoken: math.max(narration.spoken, spoken.sourceAt(start + end)),
            tracking: true,
          );
          _narration = narration;
          onProgress(narration);
        case SpeechDone():
          _watchdog?.cancel();
          _watchdog = null;
          narration = narration.copyWith(spoken: length, done: true);
          _narration = narration;
          _subscription = null;
          onProgress(narration);
        case SpeechFailed():
          _fail();
      }
    }, onError: (Object _) => _fail());
  }

  void stop() => _cancel(stopEngine: true);

  void dispose() => _cancel(stopEngine: true);

  void _arm(Duration limit) {
    _watchdog?.cancel();
    _watchdog = Timer(limit, _fail);
  }

  void _fail() {
    final had = _subscription != null || _watchdog != null;
    _cancel(stopEngine: true);
    _narration = null;
    if (had) onFailed();
  }

  void _cancel({required bool stopEngine}) {
    _watchdog?.cancel();
    _watchdog = null;
    final speaking = _subscription != null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    if (speaking && stopEngine) unawaited(_engine.stop());
  }
}
