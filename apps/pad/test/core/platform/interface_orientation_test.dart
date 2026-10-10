import 'package:aiclass_pad/core/platform/interface_orientation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 相机的方向跟着界面走（capture.md「方向与画面」）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UIKit 的界面朝向 → 相机插件的方向', () {
    test('竖屏不用对调', () {
      expect(
        ChannelInterfaceOrientationSource.cameraOrientationOf('portrait'),
        DeviceOrientation.portraitUp,
      );
      expect(
        ChannelInterfaceOrientationSource.cameraOrientationOf(
          'portraitUpsideDown',
        ),
        DeviceOrientation.portraitDown,
      );
    });

    test('横屏左右对调（UIKit 界面朝向和机身朝向的叫法相反）', () {
      expect(
        ChannelInterfaceOrientationSource.cameraOrientationOf('landscapeLeft'),
        DeviceOrientation.landscapeRight,
      );
      expect(
        ChannelInterfaceOrientationSource.cameraOrientationOf('landscapeRight'),
        DeviceOrientation.landscapeLeft,
      );
    });

    test('认不出的名字、没有名字：null', () {
      expect(
        ChannelInterfaceOrientationSource.cameraOrientationOf('unknown'),
        isNull,
      );
      expect(
        ChannelInterfaceOrientationSource.cameraOrientationOf(null),
        isNull,
      );
    });
  });

  group('通过原生通道读', () {
    const channel = MethodChannel('aiclass/interface_orientation');

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    void answer(Future<Object?> Function(MethodCall call) handler) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, handler);
    }

    test('iOS：读原生层返回的界面朝向', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      answer((call) async {
        expect(call.method, 'current');
        return 'landscapeLeft';
      });
      expect(
        await ChannelInterfaceOrientationSource().read(),
        DeviceOrientation.landscapeRight,
      );
    });

    test('iOS：原生层没有注册（插件缺失）、报错、返回空：null，相机保持插件自己的做法', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(await ChannelInterfaceOrientationSource().read(), isNull);

      answer((call) async => throw PlatformException(code: 'unavailable'));
      expect(await ChannelInterfaceOrientationSource().read(), isNull);

      answer((call) async => null);
      expect(await ChannelInterfaceOrientationSource().read(), isNull);
    });

    test('安卓和其他平台：不读（相机插件本来就按界面方向取景）', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      var asked = false;
      answer((call) async {
        asked = true;
        return 'landscapeLeft';
      });
      expect(await ChannelInterfaceOrientationSource().read(), isNull);
      expect(asked, isFalse);
    });
  });
}
