import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/presentation/widgets/scan_result_animation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 拍下之后的扫描动画（capture.md「自动扫描」）：矫正 → 文稿滤镜自上而下扫过 → 缩到相册入口。
void main() {
  const screen = Size(800, 600);
  const thumbnail = Rect.fromLTWH(24, 500, 56, 56);
  const quad = Quad(
    Offset(0.3, 0.2),
    Offset(0.7, 0.25),
    Offset(0.72, 0.8),
    Offset(0.28, 0.75),
  );
  const red = [255, 0, 0, 255];
  const gray = [200, 200, 200, 255];

  RawPixels solid(int width, int height, List<int> rgba) => RawPixels(
    rgba: Uint8List.fromList([
      for (var i = 0; i < width * height; i++) ...rgba,
    ]),
    width: width,
    height: height,
  );

  /// 照片是一整片红色（纸还没处理），处理后的纸是一整片灰色，两种颜色一看就分得开。
  Future<({ui.Image photo, ui.Image paper})> images(WidgetTester tester) async {
    final photo = await tester.runAsync(
      () => decodeRawPixels(solid(160, 90, red)),
    );
    final paper = await tester.runAsync(
      () => decodeRawPixels(solid(60, 80, gray)),
    );
    addTearDown(photo!.dispose);
    addTearDown(paper!.dispose);
    return (photo: photo, paper: paper);
  }

  Widget host(Widget child, {bool reduceMotion = false}) => Directionality(
    textDirection: TextDirection.ltr,
    child: MediaQuery(
      data: MediaQueryData(size: screen, disableAnimations: reduceMotion),
      child: Center(
        child: SizedBox.fromSize(
          size: screen,
          child: RepaintBoundary(key: const ValueKey('frame'), child: child),
        ),
      ),
    ),
  );

  Widget animation(
    ({ui.Image photo, ui.Image paper}) pictures,
    VoidCallback onDone,
  ) => ScanResultAnimation(
    photo: pictures.photo,
    paper: pictures.paper,
    quad: quad,
    frameAspectRatio: 16 / 9,
    thumbnail: thumbnail,
    onDone: onDone,
  );

  /// 当前画面上 (x, y) 的像素（红绿蓝透明度）；没画的地方是全透明。
  Future<List<int>> pixel(WidgetTester tester, Offset at) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('frame')),
    );
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!;
    });
    final i = (at.dy.round() * screen.width.round() + at.dx.round()) * 4;
    return [for (var k = 0; k < 4; k++) bytes!.getUint8(i + k)];
  }

  /// 动画各段的时长，和组件里的取法一致。
  final flatten = AppSprings.gentle.duration;
  const wipe = AppMotion.slow;
  const hold = AppMotion.fast;
  final shrink = AppSprings.gentle.duration;
  final total = flatten + wipe + hold + shrink;

  testWidgets('播完以后调用 onDone，只调用一次；没播完不调用', (tester) async {
    final pictures = await images(tester);
    var done = 0;
    await tester.pumpWidget(host(animation(pictures, () => done++)));
    await tester.pump(); // 计时从第一帧开始
    await tester.pump(total - const Duration(milliseconds: 200));
    expect(done, 0);
    await tester.pump(const Duration(milliseconds: 300));
    expect(done, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(done, 1);
  });

  testWidgets('总共约 1.7 秒（capture.md「自动扫描」）', (tester) async {
    expect(total, greaterThan(const Duration(milliseconds: 1400)));
    expect(total, lessThan(const Duration(milliseconds: 2000)));
  });

  testWidgets('开着"减少动态效果"：不播，下一帧就调用 onDone', (tester) async {
    final pictures = await images(tester);
    var done = 0;
    await tester.pumpWidget(
      host(animation(pictures, () => done++), reduceMotion: true),
    );
    await tester.pump();
    expect(done, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(done, 1);
  });

  testWidgets('扫描到一半：已扫过的上半张是处理后的纸，没扫到的下半张还是照片', (tester) async {
    final pictures = await images(tester);
    await tester.pumpWidget(host(animation(pictures, () {})));
    await tester.pump();
    // 矫正完了，亮线扫到一半多一点
    await tester.pump(flatten + wipe * 0.5);

    final flat = ScanResultAnimation.flatRect(screen, 60 / 80);
    final top = flat.topCenter + Offset(0, flat.height * 0.05);
    final bottom = flat.bottomCenter - Offset(0, flat.height * 0.05);
    expect(await pixel(tester, top), _near(gray));
    expect(await pixel(tester, bottom), _near(red));
    // 周围的画面压暗了
    final corner = await pixel(tester, const Offset(10, 10));
    expect(corner.take(3).every((v) => v < 60), isTrue);
  });

  testWidgets('播完：纸缩在相册入口那里，别处没有东西，露出下面的预览', (tester) async {
    final pictures = await images(tester);
    await tester.pumpWidget(host(animation(pictures, () {})));
    await tester.pump();
    await tester.pump(total + const Duration(milliseconds: 50));

    expect(await pixel(tester, thumbnail.center), _near(gray));
    // 屏幕中央、四个角都是透明的（动画那一层不再盖住预览）
    expect((await pixel(tester, screen.center(Offset.zero)))[3], 0);
    expect((await pixel(tester, const Offset(10, 10)))[3], 0);
    expect((await pixel(tester, const Offset(790, 590)))[3], 0);
  });

  testWidgets('快门闪一下：很快淡掉；开着"减少动态效果"不闪', (tester) async {
    await tester.pumpWidget(host(const ShutterFlash()));
    final white = await pixel(tester, const Offset(400, 300));
    expect(white[0], greaterThan(200));
    expect(white[3], greaterThan(150));

    await tester.pump();
    await tester.pump(AppMotion.fast + const Duration(milliseconds: 50));
    expect((await pixel(tester, const Offset(400, 300)))[3], 0);

    await tester.pumpWidget(host(const ShutterFlash(), reduceMotion: true));
    expect((await pixel(tester, const Offset(400, 300)))[3], 0);
  });
}

/// 红绿蓝透明度每一项相差不超过 3（不同的绘制后端取样略有出入）。
Matcher _near(List<int> expected) => predicate<List<int>>(
  (actual) =>
      [for (var i = 0; i < 4; i++) (actual[i] - expected[i]).abs() <= 3]
          .every((ok) => ok),
  'close to $expected',
);
