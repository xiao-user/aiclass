import 'package:aiclass_pad/features/capture/presentation/widgets/cover_fit.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 预览铺满屏幕、不留黑边（capture.md「方向与画面」）。
void main() {
  // iPad 的屏幕大约 1.44:1，相机预览是 16:9
  const ipad = Size(1180, 820);
  const wide = 16 / 9;

  group('coverRect / coverVisible', () {
    test('16:9 的画面放进 1.44:1 的屏幕：高度刚好，两边多出来被裁掉', () {
      final rect = coverRect(ipad, wide);
      expect(rect.height, closeTo(ipad.height, 1e-9));
      expect(rect.width, closeTo(ipad.height * wide, 1e-9));
      // 居中：左右各多出来的一样多
      expect(rect.left, closeTo(ipad.width - rect.right, 1e-9));
      expect(rect.left, lessThan(0));

      final visible = coverVisible(ipad, wide);
      expect(visible.top, closeTo(0, 1e-9));
      expect(visible.bottom, closeTo(1, 1e-9));
      // 总共裁掉约 19%，两边各 9% 多
      expect(visible.left, closeTo(0.0945, 0.002));
      expect(1 - visible.right, closeTo(visible.left, 1e-9));
      expect(visible.width, closeTo(0.811, 0.003));
    });

    test('4:3 的完整相机画面铺满 iPad：只做约 1.08 倍缩放，裁切约 7.3%', () {
      final rect = coverRect(ipad, 4 / 3);
      final visible = coverVisible(ipad, 4 / 3);
      expect(rect.width, ipad.width);
      expect(rect.height / ipad.height, closeTo(1.0793, 0.002));
      expect(visible.left, 0);
      expect(visible.right, 1);
      expect(visible.height, closeTo(0.9266, 0.002));
      expect(visible.top, closeTo(1 - visible.bottom, 1e-9));
      expect(visible.height, greaterThan(coverVisible(ipad, wide).width));
    });

    test('竖着的画面（9:16）放进横屏：宽度刚好，上下被裁', () {
      final rect = coverRect(ipad, 9 / 16);
      expect(rect.width, closeTo(ipad.width, 1e-9));
      expect(rect.top, lessThan(0));
      final visible = coverVisible(ipad, 9 / 16);
      expect(visible.left, closeTo(0, 1e-9));
      expect(visible.right, closeTo(1, 1e-9));
      // 屏幕高 820，放大后画面高 1180 / (9/16) ≈ 2098：只看得到 39%
      expect(visible.height, closeTo(0.391, 0.002));
      expect(visible.top, closeTo(1 - visible.bottom, 1e-9));
    });

    test('宽高比正好一样：不裁', () {
      final visible = coverVisible(ipad, ipad.width / ipad.height);
      expect(visible, const Rect.fromLTRB(0, 0, 1, 1));
    });

    test('竖屏（390×844）里放竖着的 3:4 画面：高度刚好，左右被裁', () {
      const phone = Size(390, 844);
      final rect = coverRect(phone, 3 / 4);
      expect(rect.height, closeTo(phone.height, 1e-9));
      final visible = coverVisible(phone, 3 / 4);
      expect(visible.top, closeTo(0, 1e-9));
      expect(visible.bottom, closeTo(1, 1e-9));
      // 屏幕宽高比 0.462，画面 0.75：左右只看得到 62%
      expect(visible.width, closeTo(0.616, 0.002));
    });
  });

  group('CoverFit', () {
    testWidgets('孩子按完整画面排版，比屏幕大的那一边被裁，不留空', (tester) async {
      tester.view.physicalSize = ipad;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Size? seen;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.fromSize(
              size: ipad,
              child: CoverFit(
                aspectRatio: wide,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    seen = constraints.biggest;
                    return const ColoredBox(color: Color(0xFFFFFFFF));
                  },
                ),
              ),
            ),
          ),
        ),
      );
      expect(seen!.height, closeTo(ipad.height, 1e-6));
      expect(seen!.width, closeTo(ipad.height * wide, 1e-6));
      // 自己占满屏幕那么大（不是孩子那么大）
      expect(tester.getSize(find.byType(CoverFit)), ipad);
      // 裁剪：画不出屏幕
      expect(find.byType(ClipRect), findsOneWidget);
    });
  });

  group('previewAspectRatio（和 CameraPreview 的算法一致）', () {
    const description = CameraDescription(
      name: 'back',
      lensDirection: CameraLensDirection.back,
      sensorOrientation: 90,
    );
    // 插件给的预览大小是传感器的方向：横着的 1920×1080
    final base = const CameraValue.uninitialized(description)
        .copyWith(isInitialized: true, previewSize: const Size(1920, 1080));

    test('按机身方向：横屏用原来的宽高比，竖屏取倒数', () {
      expect(
        previewAspectRatio(
          base.copyWith(deviceOrientation: DeviceOrientation.landscapeLeft),
        ),
        closeTo(wide, 1e-9),
      );
      expect(
        previewAspectRatio(
          base.copyWith(deviceOrientation: DeviceOrientation.portraitUp),
        ),
        closeTo(1 / wide, 1e-9),
      );
    });

    test('锁定了方向：按锁定的方向，不管机身朝哪', () {
      final locked = base.copyWith(
        deviceOrientation: DeviceOrientation.portraitUp,
        lockedCaptureOrientation: const Optional<DeviceOrientation>.of(
          DeviceOrientation.landscapeRight,
        ),
      );
      expect(previewAspectRatio(locked), closeTo(wide, 1e-9));
    });
  });
}
