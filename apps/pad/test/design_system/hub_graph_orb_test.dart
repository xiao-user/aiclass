import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  final boundaryKey = GlobalKey();
  Future<void> render(
    WidgetTester tester, {
    HubHue? hue,
    bool selected = false,
    double diameter = 64,
    bool showProgress = false,
    double? progress,
    bool tickerEnabled = true,
  }) => tester.pumpWidget(
    designApp(
      TickerMode(
        enabled: tickerEnabled,
        child: Center(
          child: RepaintBoundary(
            key: boundaryKey,
            child: ColoredBox(
              color: HubPalette.backdropBottom,
              child: HubGraphOrb(
                diameter: diameter,
                hue: hue,
                selected: selected,
                showProgress: showProgress,
                progress: progress,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  Future<Uint8List> pixels(WidgetTester tester) async {
    final bytes = await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }

  testWidgets('蓝到浅蓝主体与轮廓内发光分开，保留内凹冰白四角星', (tester) async {
    await render(tester, hue: HubHue.blue, diameter: 184);
    await tester.pump(const Duration(milliseconds: 1100));
    final frame = await pixels(tester);
    int channel(int x, int y, int c) => frame[(y * 200 + x) * 4 + c];
    // 四个轴向尖端明亮，对角向内凹，不能退回圆点或状态图标。
    for (final p in [
      const Offset(100, 100),
      const Offset(100, 80),
      const Offset(120, 100),
      const Offset(100, 120),
      const Offset(80, 100),
    ]) {
      expect(channel(p.dx.toInt(), p.dy.toInt(), 0), greaterThan(145));
    }
    expect(channel(117, 117, 0), lessThan(110));
    expect(channel(83, 83, 0), lessThan(110));
    // 内部不透明，顶部亮缘和下段浅蓝均高于上中段钴蓝。
    expect(channel(100, 52, 2), greaterThan(235));
    expect(channel(100, 52, 0), lessThan(35));
    expect(channel(100, 35, 0), greaterThan(channel(100, 52, 0)));
    expect(channel(100, 152, 0), greaterThan(channel(100, 52, 0)));
    // 离边缘足够远的蓝面从上到下单调变浅，不出现白到蓝的亮帽。
    expect(channel(100, 46, 0), lessThan(channel(100, 58, 0)));
    expect(channel(100, 58, 0), lessThan(channel(100, 68, 0)));
    // 白光贴轮廓内侧，往面内衰减，并被主体裁切。
    expect(channel(40, 100, 0), greaterThan(channel(52, 100, 0) + 12));
    expect(channel(36, 100, 0), lessThan(channel(40, 100, 0)));
    // 六边形上肩外侧不是实心矩形，主体宽高保持参考比例。
    expect(channel(45, 45, 2), lessThan(150));
    expect(channel(45, 100, 2), greaterThan(235));
  });

  testWidgets('章级真实进度仍区分未测试、零证据分数与完整掌握', (tester) async {
    final frames = <Uint8List>[];
    for (final progress in <double?>[null, 0, .5, 1]) {
      await render(
        tester,
        hue: HubHue.blue,
        showProgress: true,
        progress: progress,
      );
      await tester.pump(const Duration(milliseconds: 1100));
      frames.add(await pixels(tester));
    }
    expect(frames[0], orderedEquals(frames[1]), reason: '空环不虚构进度');
    expect(frames[2], isNot(orderedEquals(frames[1])));
    expect(frames[3], isNot(orderedEquals(frames[2])));
  });

  testWidgets('六种状态实际像素可区分，选中仍保留青色与绿色差异', (tester) async {
    final frames = <Uint8List>[];
    for (final hue in [
      null,
      HubHue.blue,
      HubHue.cyan,
      HubHue.emerald,
      HubHue.amber,
      HubHue.coral,
    ]) {
      await render(tester, hue: hue);
      await tester.pump(const Duration(milliseconds: 1100));
      frames.add(await pixels(tester));
    }
    for (var i = 0; i < frames.length; i++) {
      for (var j = i + 1; j < frames.length; j++) {
        expect(frames[i], isNot(orderedEquals(frames[j])));
      }
    }
    await render(tester, hue: HubHue.cyan, selected: true);
    await tester.pump(const Duration(milliseconds: 1100));
    final cyan = await pixels(tester);
    await render(tester, hue: HubHue.emerald, selected: true);
    await tester.pump(const Duration(milliseconds: 1100));
    final green = await pixels(tester);
    expect(cyan, isNot(orderedEquals(green)));
    // 独立观察星形上方的徽章材质色：青色蓝通道高于绿，翡翠色绿通道高于蓝。
    const center = (22 * 80 + 40) * 4;
    expect(cyan[center + 2], greaterThan(cyan[center + 1]));
    expect(green[center + 1], greaterThan(green[center + 2]));
  });

  testWidgets('选中持续循环流光，取消后回到原图且不再排帧', (tester) async {
    await render(tester, hue: HubHue.coral);
    await tester.pump(const Duration(milliseconds: 1100));
    final start = await pixels(tester);
    await render(tester, hue: HubHue.coral, selected: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = await pixels(tester);
    await tester.pump(AppMotion.graphNodeSweep);
    final end = await pixels(tester);
    expect(mid, isNot(orderedEquals(start)));
    expect(mid, isNot(orderedEquals(end)));
    // 超过一轮后仍排帧，不退回一次性流光。
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await render(tester, hue: HubHue.coral);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final reversing = await pixels(tester);
    expect(reversing, isNot(orderedEquals(end)));
    expect(reversing, isNot(orderedEquals(start)));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(await pixels(tester), orderedEquals(start));
  });

  testWidgets('主体弹簧先过冲再停在放大态，节点布局热区不变', (tester) async {
    double scale() => tester
        .widget<Transform>(find.byKey(HubGraphOrb.scaleKey))
        .transform
        .storage[0];
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    final size = tester.getSize(find.byType(HubGraphOrb));
    expect(scale(), 1);
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump();
    var peak = scale();
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      if (scale() > peak) peak = scale();
    }
    await tester.pump(const Duration(milliseconds: 1100));
    expect(peak, greaterThan(AppSizes.graphOrbSelectedScale + .005));
    expect(scale(), closeTo(AppSizes.graphOrbSelectedScale, .001));
    expect(tester.getSize(find.byType(HubGraphOrb)), size);
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(scale(), 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('匀速描边跨周期起点时仍有光带，不出现整圈熄灭帧', (tester) async {
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump();
    await tester.pump(AppMotion.graphNodeSweep * 2);
    final seam = await pixels(tester);
    await render(
      tester,
      hue: HubHue.blue,
      selected: true,
      tickerEnabled: false,
    );
    await tester.pump();
    final staticFrame = await pixels(tester);
    expect(seam, isNot(orderedEquals(staticFrame)));
  });

  testWidgets('快速取消与隐藏均停止流光，重新选中可再次播放', (tester) async {
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump(const Duration(milliseconds: 100));
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isTrue);
    await render(
      tester,
      hue: HubHue.blue,
      selected: true,
      tickerEnabled: false,
    );
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.binding.hasScheduledFrame, isFalse);
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('减少动态效果直接切换为最终选中画面', (tester) async {
    await render(
      tester,
      hue: HubHue.amber,
      selected: true,
      tickerEnabled: false,
    );
    await tester.pump(const Duration(milliseconds: 1100));
    final selected = await pixels(tester);
    await render(tester, hue: HubHue.amber);
    await tester.pump(const Duration(milliseconds: 1100));
    disableAnimationsFor(tester);
    await tester.pump();
    await render(tester, hue: HubHue.amber, selected: true);
    await tester.pump();
    expect(await pixels(tester), orderedEquals(selected));
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
