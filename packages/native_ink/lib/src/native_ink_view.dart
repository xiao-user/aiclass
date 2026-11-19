import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'native_ink_controller.dart';

class NativeInkView extends StatefulWidget {
  const NativeInkView({super.key, required this.controller});

  final NativeInkController controller;

  static const _viewType = 'native_ink/view';
  static const _channel = MethodChannel('native_ink');

  static Future<Uint8List?> captureWindow() async {
    if (!await isAvailable()) return null;
    return _channel.invokeMethod<Uint8List>('captureWindow');
  }

  static Future<bool> canCaptureWindow() async {
    if (!await isAvailable()) return true;
    try {
      return await _channel.invokeMethod<bool>('canCaptureWindow') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static bool get platformSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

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
      // ignore: no_default_cases
      default:
        return const SizedBox.shrink();
    }
  }
}
