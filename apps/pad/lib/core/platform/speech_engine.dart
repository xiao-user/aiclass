import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract interface class SpeechEngine {
  Future<bool> available();

  Stream<SpeechEvent> speak(String text, {double rate = 1});

  Future<void> stop();
}

@immutable
sealed class SpeechEvent {
  const SpeechEvent();
}

final class SpeechStarted extends SpeechEvent {
  const SpeechStarted();
}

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
      // This platform has no speech engine to stop.
    } on PlatformException {
      // Stopping speech is best effort during teardown.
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

final speechEngineProvider = Provider<SpeechEngine>(
  (ref) => const SilentSpeechEngine(),
);
