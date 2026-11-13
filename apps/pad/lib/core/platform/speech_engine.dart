import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 设备的语音合成（板书讲解的语音，docs/product/features/explain.md「语音讲解」）。
///
/// 用系统自带的：iOS 的 AVSpeechSynthesizer、安卓的 TextToSpeech，经 App 里的原生通道
/// `aiclass/speech`（iOS 在 `AppDelegate.swift`，安卓在 `SpeechChannel.kt`）。不花钱、离线可用，
/// 协议里不带音频。同一时刻只念一段：新的 [speak] 会掐掉上一段。
abstract interface class SpeechEngine {
  /// 这台设备能不能念中文。
  Future<bool> available();

  /// 念 [text]，[rate] 是语速倍数（1 是正常）。返回这一段的进度：开始、念到哪（[text] 里的
  /// UTF-16 下标）、念完、出错。取消订阅不等于停止，要停就调 [stop]。
  Stream<SpeechEvent> speak(String text, {double rate = 1});

  /// 停下正在念的那一段（没有就什么也不做）。
  Future<void> stop();
}

@immutable
sealed class SpeechEvent {
  const SpeechEvent();
}

final class SpeechStarted extends SpeechEvent {
  const SpeechStarted();
}

/// 正在念 [start]～[end] 这几个字（念的文字里的 UTF-16 下标，左闭右开）。
/// 有的安卓语音引擎报不出来，就一直没有这个事件。
final class SpeechProgress extends SpeechEvent {
  const SpeechProgress(this.start, this.end);

  final int start;
  final int end;
}

final class SpeechDone extends SpeechEvent {
  const SpeechDone();
}

final class SpeechFailed extends SpeechEvent {
  const SpeechFailed(this.reason);

  final String reason;
}

/// 不出声（测试和不支持的平台）：说自己不能念，[speak] 立即出错。
class SilentSpeechEngine implements SpeechEngine {
  const SilentSpeechEngine();

  @override
  Future<bool> available() async => false;

  @override
  Stream<SpeechEvent> speak(String text, {double rate = 1}) =>
      Stream.value(const SpeechFailed('silent'));

  @override
  Future<void> stop() async {}
}

/// 经原生通道念。原生层回调 `onStart` / `onProgress` / `onDone` / `onError`，带着 [speak] 时给的编号，
/// 已经被掐掉的那一段的回调直接丢掉。
class ChannelSpeechEngine implements SpeechEngine {
  ChannelSpeechEngine([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel(channelName) {
    _channel.setMethodCallHandler(_onCall);
  }

  static const channelName = 'aiclass/speech';
  static const language = 'zh-CN';

  final MethodChannel _channel;
  final _speaking = <int, StreamController<SpeechEvent>>{};
  int _next = 0;

  @override
  Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available', {
            'language': language,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Stream<SpeechEvent> speak(String text, {double rate = 1}) {
    final id = ++_next;
    for (final old in _speaking.values) {
      unawaited(old.close());
    }
    _speaking.clear();
    final controller = StreamController<SpeechEvent>();
    _speaking[id] = controller;
    controller.onListen = () => unawaited(_start(id, text, rate));
    controller.onCancel = () {
      _speaking.remove(id);
    };
    return controller.stream;
  }

  Future<void> _start(int id, String text, double rate) async {
    try {
      await _channel.invokeMethod<void>('speak', {
        'id': id,
        'text': text,
        'rate': rate,
        'language': language,
      });
    } on Object catch (error) {
      _emit(id, SpeechFailed('$error'), last: true);
    }
  }

  @override
  Future<void> stop() async {
    for (final old in _speaking.values) {
      unawaited(old.close());
    }
    _speaking.clear();
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // 没有原生实现：本来就没在念
    } on PlatformException {
      // 停不下来也不影响界面
    }
  }

  Future<void> _onCall(MethodCall call) async {
    final args = call.arguments;
    if (args is! Map) return;
    final id = args['id'];
    if (id is! int) return;
    switch (call.method) {
      case 'onStart':
        _emit(id, const SpeechStarted());
      case 'onProgress':
        final start = args['start'];
        final end = args['end'];
        if (start is int && end is int) _emit(id, SpeechProgress(start, end));
      case 'onDone':
        _emit(id, const SpeechDone(), last: true);
      case 'onError':
        _emit(id, SpeechFailed('${args['message'] ?? 'error'}'), last: true);
    }
  }

  void _emit(int id, SpeechEvent event, {bool last = false}) {
    final controller = _speaking[id];
    if (controller == null || controller.isClosed) return;
    controller.add(event);
    if (last) {
      _speaking.remove(id);
      unawaited(controller.close());
    }
  }
}

/// 语音合成。默认不出声（测试里没有原生通道）；真正的引擎在启动时注入（`bootstrap.dart`）。
final speechEngineProvider = Provider<SpeechEngine>(
  (ref) => const SilentSpeechEngine(),
);
