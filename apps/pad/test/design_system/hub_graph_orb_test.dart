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
    PerfTier? tier,
    double opacity = 1,
  }) {
    Widget orb = Center(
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
            opacity: opacity,
          ),
        ),
      ),
    );
    if (tier != null) {
      // 指定档位：监视器锁死；时钟用不到，但 PerfScope 要有
      final monitor = FrameBudgetMonitor(initial: tier, locked: true);
      final clock = AmbientClock(monitor: monitor);
      addTearDown(() {
        clock.dispose();
        monitor.dispose();
      });
      orb = PerfScope(monitor: monitor, clock: clock, child: orb);
    }
    return tester.pumpWidget(
      designApp(TickerMode(enabled: tickerEnabled, child: orb)),
    );
  }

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
    expect(channel(100, 52, 2), greaterThan(channel(100, 52, 0) * 2.5));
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

  testWidgets('六种状态实际像素可区分，选中仍保留 Mint 与 Green 差异', (tester) async {
    final frames = <Uint8List>[];
    for (final hue in [
      null,
      HubHue.blue,
      HubHue.mint,
      HubHue.green,
      HubHue.amber,
      HubHue.red,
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
    await render(tester, hue: HubHue.mint, selected: true);
    await tester.pump(const Duration(milliseconds: 1100));
    final mint = await pixels(tester);
    await render(tester, hue: HubHue.green, selected: true);
    await tester.pump(const Duration(milliseconds: 1100));
    final green = await pixels(tester);
    expect(mint, isNot(orderedEquals(green)));
    // 独立观察星形上方材质：Mint 比 Green 含更多蓝，避免固定旧青色色值。
    const center = (22 * 80 + 40) * 4;
    expect(
      mint[center + 2] / mint[center + 1],
      greaterThan(green[center + 2] / green[center + 1]),
    );
    expect(green[center + 1], greaterThan(green[center + 2]));
  });

  testWidgets('选中的流光演 3 圈就停（不再排帧），停下后是静态的选中画面；取消后回到原图', (tester) async {
    await render(tester, hue: HubHue.red);
    await tester.pump(const Duration(milliseconds: 1100));
    final start = await pixels(tester);
    await render(tester, hue: HubHue.red, selected: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = await pixels(tester);
    await tester.pump(AppMotion.graphNodeSweep);
    final end = await pixels(tester);
    expect(mid, isNot(orderedEquals(start)));
    expect(mid, isNot(orderedEquals(end)));
    // 一圈以后仍在演、仍排帧
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
    // 3 圈演完：不再排帧，画面是静态的选中画面（和隐藏时直接给的最终画面一样）
    await tester.pump(AppMotion.graphNodeSweep * 2);
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.binding.hasScheduledFrame, isFalse);
    final settled = await pixels(tester);
    await render(tester, hue: HubHue.red, selected: true, tickerEnabled: false);
    await tester.pump();
    expect(settled, orderedEquals(await pixels(tester)));
    expect(settled, isNot(orderedEquals(start)));
    await render(tester, hue: HubHue.red);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final reversing = await pixels(tester);
    expect(reversing, isNot(orderedEquals(settled)));
    expect(reversing, isNot(orderedEquals(start)));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(await pixels(tester), orderedEquals(start));
  });

  testWidgets('流光的圈数随档位：balanced 2 圈、lite 不演', (tester) async {
    await render(tester, hue: HubHue.blue, tier: PerfTier.balanced);
    await tester.pump(const Duration(milliseconds: 1100));
    await render(
      tester,
      hue: HubHue.blue,
      selected: true,
      tier: PerfTier.balanced,
    );
    await tester.pump();
    await tester.pump(
      AppMotion.graphNodeSweep * 2 - const Duration(milliseconds: 100),
    );
    expect(tester.binding.hasScheduledFrame, isTrue, reason: '第二圈还没演完');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '演完 2 圈就停');

    await render(tester, hue: HubHue.blue, tier: PerfTier.lite);
    await tester.pump(const Duration(milliseconds: 1100));
    await render(tester, hue: HubHue.blue, selected: true, tier: PerfTier.lite);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'lite 档不演流光');
  });

  testWidgets('opacity 在每一笔里乘进去：0 时什么都不剩，中间值介于底色和原色之间', (tester) async {
    const bg = HubPalette.backdropBottom;
    Future<Uint8List> at(double opacity) async {
      await render(tester, hue: HubHue.blue, opacity: opacity);
      await tester.pump(const Duration(milliseconds: 1100));
      return pixels(tester);
    }

    final full = await at(1);
    final faded = await at(.4);
    final gone = await at(0);
    // 球的外晕大于外形，整张图的边长是 64 + 2 * 外晕
    for (var i = 0; i < gone.length; i += 4) {
      expect(gone[i], (bg.r * 255).round(), reason: 'R @ $i');
      expect(gone[i + 1], (bg.g * 255).round(), reason: 'G @ $i');
      expect(gone[i + 2], (bg.b * 255).round(), reason: 'B @ $i');
    }
    // 中心附近（星形）：full 最亮，faded 在底色和 full 之间
    const side = 64 + 2 * 8;
    const center = ((side ~/ 2) * side + side ~/ 2) * 4;
    final bgR = (bg.r * 255).round();
    expect(full[center], greaterThan(bgR + 40));
    expect(faded[center], inInclusiveRange(bgR, full[center]));
    expect(faded[center], lessThan(full[center]));
    expect(faded[center], greaterThan(gone[center]));
  });

  testWidgets('不透明度变化只重画，不新建组件树（变淡过渡不闪）', (tester) async {
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    final before = tester.element(find.byType(HubGraphOrb));
    await render(tester, hue: HubHue.blue, opacity: .5);
    await tester.pump();
    expect(tester.element(find.byType(HubGraphOrb)), same(before));
    expect(tester.binding.hasScheduledFrame, isFalse);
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

  testWidgets('快速取消与隐藏均停止流光；取消后重新选中可再次播放，隐藏后再显示不重播', (tester) async {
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
    // 这一次选中的流光已经开始过了：隐藏又显示不重播（选中反馈是一次性的）
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.binding.hasScheduledFrame, isFalse);
    // 还没来得及演就被隐藏的，显示出来以后照常演一次
    await render(tester, hue: HubHue.blue);
    await tester.pump(const Duration(milliseconds: 1100));
    await render(
      tester,
      hue: HubHue.blue,
      selected: true,
      tickerEnabled: false,
    );
    await tester.pump();
    await render(tester, hue: HubHue.blue, selected: true);
    await tester.pump(const Duration(milliseconds: 100));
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
