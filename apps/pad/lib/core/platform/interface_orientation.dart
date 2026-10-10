import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 界面此刻朝哪，用相机插件认的 [DeviceOrientation] 表示（capture.md「方向与画面」）。
///
/// 为什么需要它：iOS 上的相机插件读的是机身的物理朝向。平板平放在桌上拍纸时机身是
/// faceUp / faceDown，插件没有这种方向，一律当竖屏——界面是横屏，取景却是竖的，拍下来的照片
/// 也是竖的。拍题的相机页改用界面的朝向，再让相机锁定成它。
///
/// 只有 iOS 要读（安卓的相机插件本来就按界面方向取景）；读不到时返回 null，相机保持插件
/// 自己的做法。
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

  /// UIKit 的界面朝向名字（原生层返回的）换成相机插件的方向。
  ///
  /// 左右要对调：UIKit 的 `UIInterfaceOrientation.landscapeLeft` 是 Home 键在左边，而
  /// 相机插件用的是 `UIDeviceOrientation` 的叫法，同一个姿势（Home 键在左边）叫 landscapeRight
  /// （这是 UIKit 自己留下的反着叫的约定：同一个整数值，界面朝向和机身朝向的左右相反）。
  /// 竖屏不用对调。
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
