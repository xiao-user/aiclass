import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// 书页里的光（讲题过程页的主视觉）：自绘的光看不到内部状态，所以这里把画面真的画出来、
/// 比较像素——光是不是从没有到有、是不是一直在动、"减少动态效果"和暂停时是不是完整的静止画。
void main() {
  // 深色底：白 / 薄荷青的光与底色分开，光点也看得见。
  const background = Color(0xFF101418);
  const backgroundSum = 0x10 + 0x14 + 0x18;
  final key = GlobalKey();

  Widget glow({
    double size = AppSizes.preparingBook,
    bool playing = true,
    String? semanticsLabel,
  }) => RepaintBoundary(
    key: key,
    child: ColoredBox(
      color: background,
      child: Center(
        child: BookGlow(
          size: size,
          playing: playing,
          semanticsLabel: semanticsLabel,
        ),
      ),
    ),
  );

  Future<void> pumpGlow(
    WidgetTester tester, {
    double size = AppSizes.preparingBook,
    bool playing = true,
    String? semanticsLabel,
    Brightness brightness = Brightness.light,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(
      size + 120,
      size * BookGlow.aspect + 120,
    );
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      designApp(
        glow(size: size, playing: playing, semanticsLabel: semanticsLabel),
        brightness: brightness,
      ),
    );
  }

  /// 当前画面的 RGBA 像素。
  Future<Uint8List> pixels(WidgetTester tester) async {
    final bytes = await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      final bytes = data!.buffer.asUint8List();
      image.dispose();
      return bytes;
    });
    return bytes!;
  }

  /// 书的上方（书顶以上）比底色亮的像素数：只有光会画到这一带。
  Future<int> lightAboveBook(WidgetTester tester, {int threshold = 12}) async {
    final data = await pixels(tester);
    final book = tester.getRect(find.byType(BookGlow));
    final bookTop =
        book.bottom - tester.getSize(find.byType(FlippingBook)).height;
    final width = tester.view.physicalSize.width.round();
    var count = 0;
    for (var y = 0; y < bookTop.floor(); y++) {
      for (var x = book.left.floor(); x < book.right.ceil(); x++) {
        final i = (y * width + x) * 4;
        if (data[i] + data[i + 1] + data[i + 2] >
            backgroundSum + threshold) {
          count++;
        }
      }
    }
    return count;
  }

  /// 书顶以上那一带的像素（只看光，不看翻动的书）。
  Future<Uint8List> lightBand(WidgetTester tester) async {
    final data = await pixels(tester);
    final book = tester.getRect(find.byType(BookGlow));
    final bookTop =
        book.bottom - tester.getSize(find.byType(FlippingBook)).height;
    final width = tester.view.physicalSize.width.round();
    return data.sublist(0, (bookTop.floor() - 1) * width * 4);
  }

  Future<void> run(WidgetTester tester, int ms) async {
    for (var elapsed = 0; elapsed < ms; elapsed += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('大小：宽 size，高 size × aspect；书是同一本 FlippingBook', (tester) async {
    await pumpGlow(tester, size: 160);
    expect(
      tester.getSize(find.byType(BookGlow)),
      const Size(160, 160 * BookGlow.aspect),
    );
    expect(find.byType(FlippingBook), findsOneWidget);
  });

  testWidgets('光从书页缝里升起来：一开始没有，一两秒后书的上方有光，之后一直亮着', (tester) async {
    await pumpGlow(tester);
    await tester.pump(); // 第一帧：光的时钟还没有走
    expect(await lightAboveBook(tester), lessThan(40), reason: '一开始不该有光');

    await run(tester, 2200);
    final lit = await lightAboveBook(tester);
    expect(lit, greaterThan(300), reason: '光应该从书页开口升到书的上方');

    await run(tester, 4000);
    expect(
      await lightAboveBook(tester),
      greaterThan(300),
      reason: '光不是闪一下就没有，呼吸时也一直亮着',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('光点一直在升起：书上方那一带过一会儿就不一样了', (tester) async {
    await pumpGlow(tester);
    await run(tester, 2500);
    final a = await lightBand(tester);
    await run(tester, 600);
    final b = await lightBand(tester);
    expect(a, isNot(b));
  });

  testWidgets('没有大星光：主视觉就是书和光', (tester) async {
    await pumpGlow(tester);
    await run(tester, 600);
    expect(find.byType(AiSparkle), findsNothing);
  });

  testWidgets('playing: false：初次就是完整、静止的一张画（书定格、光完整）', (tester) async {
    await pumpGlow(tester, playing: false);
    expect(
      tester.widget<FlippingBook>(find.byType(FlippingBook)).playing,
      isFalse,
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(await lightAboveBook(tester), greaterThan(300));
    final a = await pixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(await pixels(tester), a);
  });

  group('减少动态效果', () {
    testWidgets('画面静止：不再排帧，隔多久都一样，还是一张有光的完整画面', (tester) async {
      disableAnimationsFor(tester);
      await pumpGlow(tester);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, isFalse);
      final a = await pixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(await pixels(tester), a);
      expect(await lightAboveBook(tester), greaterThan(300));
    });
  });

  testWidgets('TickerMode 隐藏时暂停，恢复时保留位置、不追赶隐藏期间的时间', (tester) async {
    var enabled = true;
    late StateSetter update;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      designApp(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: background,
            child: Center(
              child: StatefulBuilder(
                builder: (_, setState) {
                  update = setState;
                  return TickerMode(
                    enabled: enabled,
                    child: const BookGlow(size: AppSizes.preparingBook),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    await run(tester, 2500);
    final before = await pixels(tester);

    update(() => enabled = false);
    await tester.pump();
    final paused = await pixels(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(await pixels(tester), paused);

    update(() => enabled = true);
    await tester.pump();
    expect(await pixels(tester), paused, reason: '恢复的第一帧不跳时间');
    await run(tester, 600);
    expect(await pixels(tester), isNot(paused));
    expect(await pixels(tester), isNot(before));
  });

  testWidgets('读屏：传了说明就读，不传就不读', (tester) async {
    await pumpGlow(tester, semanticsLabel: '正在准备讲解');
    expect(find.bySemanticsLabel('正在准备讲解'), findsOneWidget);

    await pumpGlow(tester);
    expect(find.bySemanticsLabel('正在准备讲解'), findsNothing);
  });

  testWidgets('深色主题、紧凑窗口和更大的尺寸都能画出来', (tester) async {
    for (final size in [
      AppSizes.preparingBookCompact,
      AppSizes.preparingBook,
      320.0,
    ]) {
      await pumpGlow(tester, size: size, brightness: Brightness.dark);
      await run(tester, 1000);
      expect(find.byType(BookGlow), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
