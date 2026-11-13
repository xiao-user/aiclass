import 'dart:async';

import 'package:aiclass_pad/core/platform/speech_engine.dart';

/// 假的语音合成：记下叫它念了什么、停了几次；测试自己决定什么时候开口、念到哪、念完、出错。
class FakeSpeechEngine implements SpeechEngine {
  FakeSpeechEngine({this.isAvailable = true});

  bool isAvailable;
  final spoken = <({String text, double rate})>[];
  int stops = 0;
  StreamController<SpeechEvent>? _current;

  /// 正在念（叫念了，还没念完、没被停）。
  bool get speaking => _current != null;

  String? get lastText => spoken.isEmpty ? null : spoken.last.text;

  @override
  Future<bool> available() async => isAvailable;

  @override
  Stream<SpeechEvent> speak(String text, {double rate = 1}) {
    unawaited(_current?.close());
    final controller = StreamController<SpeechEvent>();
    _current = controller;
    spoken.add((text: text, rate: rate));
    return controller.stream;
  }

  @override
  Future<void> stop() async {
    stops++;
    final current = _current;
    _current = null;
    await current?.close();
  }

  void start() => _current?.add(const SpeechStarted());

  /// 正在念 [start]～[end]（念的文字里的 UTF-16 下标）。
  void progress(int start, int end) => _current?.add(SpeechProgress(start, end));

  void done() {
    final current = _current;
    _current = null;
    current
      ?..add(const SpeechDone())
      ..close();
  }

  void fail() {
    final current = _current;
    _current = null;
    current
      ?..add(const SpeechFailed('fake'))
      ..close();
  }
}
