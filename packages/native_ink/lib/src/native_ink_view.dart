import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'native_ink_controller.dart';

/// 原生手写画布。背景透明：纸张颜色、网格由外面的 Flutter 组件在下面画。
class NativeInkView extends StatefulWidget {
  const NativeInkView({super.key, required this.controller});

  final NativeInkController controller;

  static const _viewType = 'native_ink/view';
  static const _channel = MethodChannel('native_ink');

  /// 整个 Flutter 窗口（含原生画布）的 PNG；不支持的平台由调用方使用 Flutter 截图。
  static Future<Uint8List?> captureWindow() async {
    if (!await isAvailable()) return null;
    return _channel.invokeMethod<Uint8List>('captureWindow');
  }

  /// 原生截图的能力独立于书写；不支持时不能用遗漏原生笔迹的图降级。
  static Future<bool> canCaptureWindow() async {
    if (!await isAvailable()) return true; // 桌面、测试使用 Flutter 截图。
    try {
      return await _channel.invokeMethod<bool>('canCaptureWindow') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// 当前平台有没有原生实现（iOS 还需要 14 以上，见 [isAvailable]）。
  static bool get platformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// 原生侧确认可以使用。不支持的平台、插件没有注册（例如测试环境）时返回 false。
  static Future<bool> isAvailable() async {
    if (!platformSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  State<NativeInkView> createState() => _NativeInkViewState();
}

class _NativeInkViewState extends State<NativeInkView> {
  // 画布要独占触摸：否则外层的滚动、返回手势会抢走笔画
  static final _gestures = <Factory<OneSequenceGestureRecognizer>>{
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };

  @override
  void didUpdateWidget(NativeInkView oldWidget) {
    super.didUpdateWidget(oldWidget);
    assert(
      identical(oldWidget.controller, widget.controller),
      'NativeInkView 不支持中途更换 controller',
    );
  }

  @override
  void dispose() {
    widget.controller.detach();
    super.dispose();
  }

  void _created(int id) => widget.controller.attach(id);

  void _failed(Object error) {
    if (mounted) widget.controller.reportError(error);
  }

  @override
  Widget build(BuildContext context) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return UiKitView(
          viewType: NativeInkView._viewType,
          creationParamsCodec: const StandardMessageCodec(),
          gestureRecognizers: _gestures,
          onPlatformViewCreated: _created,
        );
      case TargetPlatform.android:
        // Hybrid Composition：原生视图放在真实的窗口层级里，前缓冲低延迟渲染才生效
        return PlatformViewLink(
          viewType: NativeInkView._viewType,
          surfaceFactory: (context, controller) => AndroidViewSurface(
            controller: controller as AndroidViewController,
            gestureRecognizers: _gestures,
            hitTestBehavior: PlatformViewHitTestBehavior.opaque,
          ),
          onCreatePlatformView: (params) {
            final controller =
                PlatformViewsService.initExpensiveAndroidView(
                    id: params.id,
                    viewType: NativeInkView._viewType,
                    layoutDirection: TextDirection.ltr,
                    creationParamsCodec: const StandardMessageCodec(),
                    onFocus: () => params.onFocusChanged(true),
                  )
                  ..addOnPlatformViewCreatedListener(
                    params.onPlatformViewCreated,
                  )
                  ..addOnPlatformViewCreatedListener(_created);
            unawaited(controller.create().catchError(_failed));
            return controller;
          },
        );
      // 其他平台（含鸿蒙，M2 接 Pen Kit）：使用方应先用 isAvailable 判断，不会走到这里
      // ignore: no_default_cases
      default:
        return const SizedBox.shrink();
    }
  }
}
