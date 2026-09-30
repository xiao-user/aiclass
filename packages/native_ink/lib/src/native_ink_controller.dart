import 'dart:async';

import 'package:flutter/services.dart';

import 'ink_stroke_data.dart';

/// 与一个原生画布通信（docs/tech/native-ink.md「通道协议」）。
///
/// 画布创建之前发出的命令会排队，创建后按顺序补发，使用方不用关心时序。
class NativeInkController {
  NativeInkController({
    this.onStrokeFinished,
    this.onEraseAt,
    this.onStylusDetected,
    this.onError,
  });

  /// 写完了一笔。id 由原生侧生成，使用方把它记入自己的笔迹数据。
  ValueChanged<InkStrokeData>? onStrokeFinished;

  /// 橡皮模式下，橡皮经过的位置（画布内的逻辑像素）。擦掉哪几笔由使用方判断。
  ValueChanged<Offset>? onEraseAt;

  /// 第一次检测到手写笔。
  VoidCallback? onStylusDetected;

  /// 原生画布出错：创建失败，或者命令执行失败。使用方可以据此改用 Flutter 绘制的画布。
  ValueChanged<Object>? onError;

  MethodChannel? _channel;
  final List<(String, Object?)> _pending = [];

  bool get attached => _channel != null;

  /// 由 [NativeInkView] 在原生画布创建后调用。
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

  /// 由 [NativeInkView] 在原生画布创建失败时调用。
  void reportError(Object error) => onError?.call(error);

  Future<void> setPen({required Color color, required double width}) => _invoke(
    'setTool',
    {'tool': 'pen', 'color': color.toARGB32(), 'width': width},
  );

  Future<void> setEraser() => _invoke('setTool', {'tool': 'eraser'});

  /// 只接受手写笔（防手掌误触）。
  Future<void> setStylusOnly(bool value) =>
      _invoke('setStylusOnly', {'value': value});

  /// 用这些笔迹替换画布上的全部内容（载入、换主题配色时）。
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

  /// 命令失败不抛给调用方（调用方通常不等待结果），统一交给 [onError]。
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
