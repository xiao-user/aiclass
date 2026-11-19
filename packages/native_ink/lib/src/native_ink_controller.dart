import 'dart:async';

import 'package:flutter/services.dart';

import 'ink_stroke_data.dart';

class NativeInkController {
  NativeInkController({
    this.onStrokeFinished,
    this.onEraseAt,
    this.onStylusDetected,
    this.onError,
  });

  ValueChanged<InkStrokeData>? onStrokeFinished;

  ValueChanged<Offset>? onEraseAt;

  VoidCallback? onStylusDetected;

  ValueChanged<Object>? onError;

  MethodChannel? _channel;
  final List<(String, Object?)> _pending = [];

  bool get attached => _channel != null;

  void attach(int viewId) {
    final channel = MethodChannel('native_ink/$viewId')
      ..setMethodCallHandler(_handle);
    _channel = channel;
    final pending = [..._pending];
    _pending.clear();
    for (final (method, arguments) in pending) {
      unawaited(_send(channel, method, arguments));
    }
  }

  void detach() {
    _channel?.setMethodCallHandler(null);
    _channel = null;
  }

  void reportError(Object error) => onError?.call(error);

  Future<void> setPen({required Color color, required double width}) => _invoke(
    'setTool',
    {'tool': 'pen', 'color': color.toARGB32(), 'width': width},
  );

  Future<void> setEraser() => _invoke('setTool', {'tool': 'eraser'});

  Future<void> setStylusOnly(bool value) =>
      _invoke('setStylusOnly', {'value': value});

  Future<void> setStrokes(List<InkStrokeData> strokes) =>
      _invoke('setStrokes', {
        'strokes': [for (final s in strokes) s.toMap()],
      });

  Future<void> addStroke(InkStrokeData stroke) =>
      _invoke('addStroke', {'stroke': stroke.toMap()});

  Future<void> removeStrokes(Iterable<String> ids) =>
      _invoke('removeStrokes', {'ids': ids.toList()});

  Future<void> clear() => _invoke('clear');

  Future<void> _invoke(String method, [Object? arguments]) async {
    final channel = _channel;
    if (channel == null) {
      _pending.add((method, arguments));
      return;
    }
    await _send(channel, method, arguments);
  }

  Future<void> _send(
    MethodChannel channel,
    String method,
    Object? arguments,
  ) async {
    try {
      await channel.invokeMethod<void>(method, arguments);
    } on PlatformException catch (e) {
      onError?.call(e);
    } on MissingPluginException catch (e) {
      onError?.call(e);
    }
  }

  Future<Object?> _handle(MethodCall call) async {
    final arguments = call.arguments;
    switch (call.method) {
      case 'strokeFinished':
        final map = (arguments as Map<Object?, Object?>)['stroke'];
        onStrokeFinished?.call(
          InkStrokeData.fromMap(map! as Map<Object?, Object?>),
        );
      case 'eraseAt':
        final map = arguments as Map<Object?, Object?>;
        onEraseAt?.call(
          Offset((map['x']! as num).toDouble(), (map['y']! as num).toDouble()),
        );
      case 'stylusDetected':
        onStylusDetected?.call();
    }
    return null;
  }
}
