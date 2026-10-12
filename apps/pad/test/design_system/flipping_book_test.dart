import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// 翻页的书（等 AI 的加载动画）：自绘的动画看不到内部状态，所以这里把画面真的画出来，
/// 比较像素：出现时是从小到大、时间在走、展开以后画面不一样、"减少动态效果"时是静止的。
void main() {
  // 底色用中灰：纸（白）、封面（薄荷）、半透明的扇面都和它分得开
  const background = Color(0xFF808080);
  final key = GlobalKey();

  Widget book({
    bool expanded = false,
    double size = AppSizes.loadingBook,
    String? semanticsLabel,
  }) => RepaintBoundary(
    key: key,
    child: ColoredBox(
      color: background,
      child: Center(
        child: FlippingBook(
          expanded: expanded,
          size: size,
          semanticsLabel: semanticsLabel,
        ),
      ),
    ),
  );

  Future<void> pumpBook(
    WidgetTester tester, {
    bool expanded = false,
    double size = AppSizes.loadingBook,
    Brightness brightness = Brightness.light,
    String? semanticsLabel,
  }) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 400);
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      designApp(
        book(expanded: expanded, size: size, semanticsLabel: semanticsLabel),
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
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  /// 画面里"不是底色"的像素的外框宽度。[threshold] 是和底色的最小色差：默认 48，忽略很淡的光晕和影子；
  /// 要看淡入中的画面时调小。
  Future<int> paintedWidth(WidgetTester tester, {int threshold = 48}) async {
    final data = await pixels(tester);
    const width = 400;
    var left = width;
    var right = -1;
    for (var i = 0; i < data.length; i += 4) {
      final differs =
          (data[i] - 0x80).abs() > threshold ||
          (data[i + 1] - 0x80).abs() > threshold ||
          (data[i + 2] - 0x80).abs() > threshold;
      if (!differs) continue;
      final x = (i ~/ 4) % width;
      if (x < left) left = x;
      if (x > right) right = x;
    }
    return right < left ? 0 : right - left + 1;
  }

  /// 画面里"白纸"的像素数：书本形态是大片的白纸，展开成半透明的扇面以后纸都染上了薄荷色。
  Future<int> paperPixels(WidgetTester tester) async {
    final data = await pixels(tester);
    var count = 0;
    for (var i = 0; i < data.length; i += 4) {
      if (data[i] > 225 && data[i + 1] > 225 && data[i + 2] > 225) count++;
    }
    return count;
  }

  /// 一帧的几个数：最亮的纸有多白（淡入没结束时到不了 255）、书（不算光晕）画出来多宽、
  /// [box] 外面被光晕或影子染到的像素有多少。
  Future<({int paper, int width, int outside})> look(
    WidgetTester tester,
    Rect box,
  ) async {
    final data = await pixels(tester);
    var paper = 0;
    var left = 400;
    var right = -1;
    var outside = 0;
    for (var i = 0; i < data.length; i += 4) {
      final r = data[i];
      final g = data[i + 1];
      final b = data[i + 2];
      paper = math.max(paper, math.min(r, math.min(g, b)));
      final x = (i ~/ 4) % 400;
      final y = (i ~/ 4) ~/ 400;
      if ((r - 0x80).abs() > 48 ||
          (g - 0x80).abs() > 48 ||
          (b - 0x80).abs() > 48) {
        if (x < left) left = x;
        if (x > right) right = x;
      }
      if (!box.contains(Offset(x + 0.5, y + 0.5)) &&
          (r != 0x80 || g != 0x80 || b != 0x80)) {
        outside++;
      }
    }
    return (
      paper: paper,
      width: right < left ? 0 : right - left + 1,
      outside: outside,
    );
  }

  Future<void> run(WidgetTester tester, int ms) async {
    for (var elapsed = 0; elapsed < ms; elapsed += 50) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('大小：宽 size，高 size × aspect', (tester) async {
    await pumpBook(tester, size: 160);
    expect(
      tester.getSize(find.byType(FlippingBook)),
      const Size(160, 160 * FlippingBook.aspect),
    );
  });

  testWidgets('出现时从小到大：刚出现比稳定以后小得多（淡入的画面也算，只比大小）', (tester) async {
    await pumpBook(tester);
    await tester.pump(const Duration(milliseconds: 30));
    final first = await paintedWidth(tester, threshold: 8);

    await run(tester, 800);
    final settled = await paintedWidth(tester, threshold: 8);

    expect(settled, greaterThan(AppSizes.loadingBook * 0.8));
    expect(first, lessThan(settled * 0.75));
  });

  testWidgets('淡入时光晕和影子不被切在画面框上：框外也染得到，淡入结束的那一帧没有突然放开', (tester) async {
    await pumpBook(tester);
    // 画面框外留 4 像素的边：框边上的抗锯齿不算
    final box = tester.getRect(find.byType(FlippingBook)).inflate(4);
    var checked = 0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      final frame = await look(tester, box);
      // 淡入进行中（纸还没到最白）、书已经长到接近原大小：光晕比画面框大，框外一定染到了
      if (frame.paper < 245 && frame.width > AppSizes.loadingBook * 0.75) {
        checked++;
        expect(
          frame.outside,
          greaterThan(0),
          reason: '第 ${i + 1} 帧：光晕被切在画面框上',
        );
      }
    }
    expect(checked, greaterThan(0), reason: '没有淡入中的帧可查：时间或阈值要调');
  });

  testWidgets('一直在翻：书页每一拍都在封面上方抬起落下，翻几个周期都不停', (tester) async {
    await pumpBook(tester);
    await run(tester, 1000);
    final rect = tester.getRect(find.byType(FlippingBook));
    // 封面上沿的上方：书整体上下浮动只有几个像素，所以只数这一带里翻起来的页子
    final band = Rect.fromLTRB(
      rect.left,
      rect.top,
      rect.right,
      rect.top + rect.height * 0.2,
    );

    Future<int> lifted() async {
      final data = await pixels(tester);
      var count = 0;
      for (var y = band.top.floor(); y < band.bottom.floor(); y++) {
        for (var x = band.left.floor(); x < band.right.floor(); x++) {
          final i = (y * 400 + x) * 4;
          if ((data[i] - 0x80).abs() > 48 ||
              (data[i + 1] - 0x80).abs() > 48 ||
              (data[i + 2] - 0x80).abs() > 48) {
            count++;
          }
        }
      }
      return count;
    }

    // 两个周期里每 0.1 秒量一次，再过一阵（第 20 秒附近）又量一次：每个窗口里都在变
    for (final startAt in [0, 18000]) {
      if (startAt > 0) await run(tester, startAt);
      final counts = <int>[];
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        counts.add(await lifted());
      }
      final spread =
          counts.reduce((a, b) => a > b ? a : b) -
          counts.reduce((a, b) => a < b ? a : b);
      expect(spread, greaterThan(150), reason: '${startAt}ms 之后：$counts');
    }
  });

  testWidgets('展开成扇形：白纸变成半透明的薄荷色扇面；改回去又是白纸', (tester) async {
    // 直接以展开的形态出现
    await pumpBook(tester, expanded: true);
    await run(tester, 1500);
    final fanPaper = await paperPixels(tester);

    // 书本形态：大片的白纸
    await pumpBook(tester);
    await run(tester, 1500);
    final bookPaper = await paperPixels(tester);
    expect(bookPaper, greaterThan(fanPaper * 4));

    // 同一本书中途展开：过渡结束以后和直接展开的一样；再收拢：白纸回来
    await pumpBook(tester, expanded: true);
    await run(tester, 2000);
    expect(await paperPixels(tester), lessThan(bookPaper ~/ 2));
    await pumpBook(tester);
    await run(tester, 2000);
    expect(await paperPixels(tester), greaterThan(fanPaper * 4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('展开时同一个组件接着翻：没有重新创建', (tester) async {
    await pumpBook(tester);
    final state = tester.state(find.byType(FlippingBook));
    await run(tester, 500);
    await pumpBook(tester, expanded: true);
    expect(tester.state(find.byType(FlippingBook)), same(state));
  });

  group('减少动态效果', () {
    testWidgets('画面是静止的：不再排帧，隔多久都一样', (tester) async {
      disableAnimationsFor(tester);
      await pumpBook(tester);
      await tester.pump();
      final a = await pixels(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(seconds: 2));
      final b = await pixels(tester);
      expect(a, b);
      // 是一本书，不是空白：有内容、一页翻到半空
      expect(
        await paintedWidth(tester),
        greaterThan(AppSizes.loadingBook * 0.8),
      );
    });

    testWidgets('展开直接到位（定格的扇面），没有过渡', (tester) async {
      disableAnimationsFor(tester);
      await pumpBook(tester);
      final bookLook = await pixels(tester);
      await pumpBook(tester, expanded: true);
      await tester.pump();
      final fanLook = await pixels(tester);
      expect(fanLook, isNot(bookLook));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  testWidgets('读屏：传了说明就读，不传就不读', (tester) async {
    await pumpBook(tester, semanticsLabel: '翻页的书');
    expect(find.bySemanticsLabel('翻页的书'), findsOneWidget);

    await pumpBook(tester);
    expect(find.bySemanticsLabel('翻页的书'), findsNothing);
  });

  testWidgets('深色主题、各种大小都能画出来', (tester) async {
    for (final size in [96.0, AppSizes.loadingBook, 320.0]) {
      await pumpBook(tester, size: size, brightness: Brightness.dark);
      await run(tester, 600);
      await pumpBook(tester, size: size, expanded: true);
      await run(tester, 1500);
    }
    expect(tester.takeException(), isNull);
  });

  group('ThinkingView', () {
    Widget thinking({bool deep = false, String message = '正在识别…'}) =>
        ThinkingView(deep: deep, message: message);

    testWidgets('一本书 + 一句说明；deep 时说明淡入新的一句，书不重来', (tester) async {
      Future<void> pump({required bool deep, required String message}) =>
          tester.pumpWidget(designApp(thinking(deep: deep, message: message)));

      await pump(deep: false, message: '正在识别…');
      expect(find.byType(FlippingBook), findsOneWidget);
      expect(find.text('正在识别…'), findsOneWidget);
      final state = tester.state(find.byType(FlippingBook));

      await pump(deep: true, message: '马上就好…');
      await tester.pump(const Duration(milliseconds: 100));
      // 交叉淡入：这一小会儿两句都在
      expect(find.text('马上就好…'), findsOneWidget);
      expect(find.text('正在识别…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('正在识别…'), findsNothing);
      expect(find.text('马上就好…'), findsOneWidget);
      expect(tester.state(find.byType(FlippingBook)), same(state));
      expect(
        tester.widget<FlippingBook>(find.byType(FlippingBook)).expanded,
        isTrue,
      );
    });

    testWidgets('地方不够就让书小一点；字号放大到 130% 也不溢出', (tester) async {
      Future<void> pumpIn(Size size, {double scale = 1}) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          designApp(
            thinking(message: '正在识别整页，会把每道题分开…'),
            textScaler: TextScaler.linear(scale),
          ),
        );
        await tester.pump(const Duration(milliseconds: 600));
      }

      await pumpIn(const Size(800, 900));
      expect(
        tester.getSize(find.byType(FlippingBook)).width,
        AppSizes.loadingBook,
      );

      await pumpIn(const Size(800, 260));
      final small = tester.getSize(find.byType(FlippingBook)).width;
      expect(small, lessThan(AppSizes.loadingBook));
      expect(tester.takeException(), isNull);

      await pumpIn(const Size(320, 520), scale: 1.3);
      expect(
        tester.getSize(find.byType(FlippingBook)).width,
        lessThanOrEqualTo(320 * 0.9),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
