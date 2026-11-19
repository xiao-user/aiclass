import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract interface class InterfaceOrientationSource {
  Future<DeviceOrientation?> read();
}

class ChannelInterfaceOrientationSource implements InterfaceOrientationSource {
  static const _channel = MethodChannel('aiclass/interface_orientation');

  @override
  Future<DeviceOrientation?> read() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      return cameraOrientationOf(
        await _channel.invokeMethod<String>('current'),
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  @visibleForTesting
  static DeviceOrientation? cameraOrientationOf(String? uiKitName) =>
      switch (uiKitName) {
        'portrait' => DeviceOrientation.portraitUp,
        'portraitUpsideDown' => DeviceOrientation.portraitDown,
        'landscapeLeft' => DeviceOrientation.landscapeRight,
        'landscapeRight' => DeviceOrientation.landscapeLeft,
        _ => null,
      };
}

final interfaceOrientationSourceProvider = Provider<InterfaceOrientationSource>(
  (ref) => ChannelInterfaceOrientationSource(),
);
