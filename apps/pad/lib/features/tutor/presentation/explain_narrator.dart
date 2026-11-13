import 'dart:async';
import 'dart:math' as math;

import '../../../core/platform/speech_engine.dart';
import '../domain/explain_playback.dart';
import '../domain/explain_speech.dart';

/// 板书讲解的语音（docs/tech/explain-agent.md 第 7 节「语音」）：一次念一拍，把语音引擎报的进度
/// 对回这一拍 `say` 的字数，交给页面当时钟（[Narration]）。
///
/// 新的 [speak]、[stop] 都先掐掉上一段；引擎出错、迟迟不开口或念到一半没了回音，报 [onFailed]，
/// 页面转成静音接着播。
class ExplainNarrator {
  ExplainNarrator(
    this._engine, {
    required this.onProgress,
    required this.onFailed,
  });

  final SpeechEngine _engine;

  /// 念到哪了（开始念、念到某个字、念完）。
  final void Function(Narration narration) onProgress;

  /// 念不了：没有中文语音、合成出错、太久没有回音。
  final void Function() onFailed;

  /// 叫念以后多久还没开口就算念不了。
  static const startLimit = Duration(seconds: 4);

  /// 念一段最多等多久没有回音（按最慢每秒 2 个字估，再宽限几秒）。
  static Duration silenceLimit(String text, double speed) => Duration(
    milliseconds: (text.length / (2 * math.max(speed, 0.5)) * 1000).round() + 4000,
  );

  StreamSubscription<SpeechEvent>? _subscription;
  Timer? _watchdog;
  Narration? _narration;

  /// 引擎报过一次念到哪，之后就当它报得出（一次观看里不变）。
  bool _tracking = false;

  bool get tracking => _tracking;

  /// 正在念的那一拍（没在念、停了、念完了都是 null）。
  int? get speaking => _subscription == null ? null : _narration?.beat;

  /// 最近一次的进度（换拍、停下以后仍留着，页面用它判断这一拍念没念完）。
  Narration? get narration => _narration;

  /// 念第 [beat] 拍，从 `say` 的第 [from] 个字开始（暂停后接着念时传最近的标点处）。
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
    _subscription = _engine
        .speak(text, rate: speed)
        .listen(
          (event) {
            switch (event) {
              case SpeechStarted():
                _arm(silenceLimit(text, speed));
                onProgress(narration);
              case SpeechProgress(:final end):
                _tracking = true;
                _arm(silenceLimit(text, speed));
                narration = narration.copyWith(
                  spoken: math.max(
                    narration.spoken,
                    spoken.sourceAt(start + end),
                  ),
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
          },
          onError: (Object _) => _fail(),
        );
  }

  /// 停下（暂停、静音、离开、打开求助）。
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
