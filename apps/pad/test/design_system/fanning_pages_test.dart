import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  const background = Color(0xFF808080);
  final key = GlobalKey();

  Future<void> pumpPages(WidgetTester tester, {Widget? child}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 240);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      designApp(
        RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: background,
            child: Center(child: child ?? const FanningPages()),
          ),
        ),
      ),
    );
  }

  Future<void> advance(WidgetTester tester, int milliseconds) async {
    for (var elapsed = 0; elapsed < milliseconds; elapsed += 20) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<Uint8List> pixels(WidgetTester tester) async {
    return (await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      final bytes = Uint8List.fromList(data!.buffer.asUint8List());
      image.dispose();
      return bytes;
    }))!;
  }

  double difference(Uint8List a, Uint8List b) {
    var total = 0;
    for (var i = 0; i < a.length; i++) {
      total += (a[i] - b[i]).abs();
    }
    return total / a.length;
  }

  testWidgets('旋转透视页片没有暗投影或边界外绘制，两侧不再镜像同步扇动', (tester) async {
    await pumpPages(tester);
    expect(tester.getSize(find.byType(FanningPages)), const Size(280, 168));
    await advance(tester, 600);
    final data = await pixels(tester);
    final box = tester.getRect(find.byType(FanningPages));
    var painted = 0;
    var asymmetry = 0;
    var outside = 0;
    for (var y = 0; y < 240; y++) {
      for (var x = 0; x < 320; x++) {
        final i = (y * 320 + x) * 4;
        final mirror = (y * 320 + 319 - x) * 4;
        for (var channel = 0; channel < 3; channel++) {
          asymmetry += (data[i + channel] - data[mirror + channel]).abs();
        }
        expect(data[i + 1], greaterThanOrEqualTo(127), reason: '不应有暗投影');
        final changed =
            data[i] != 128 || data[i + 1] != 128 || data[i + 2] != 128;
        if (changed) {
          painted++;
          if (!box.contains(Offset(x.toDouble(), y.toDouble()))) outside++;
        }
      }
    }
    expect(painted, greaterThan(10000));
    expect(asymmetry / data.length, greaterThan(0.1));
    expect(outside, 0);
  });

  testWidgets('首次淡入、持续变化，完整一轮回到同一画面且接缝连续', (tester) async {
    await pumpPages(tester);
    await advance(tester, 40);
    final entering = await pixels(tester);
    await advance(tester, 600);
    final start = await pixels(tester);
    expect(difference(entering, start), greaterThan(2));
    await advance(tester, 400);
    final middle = await pixels(tester);
    expect(difference(start, middle), greaterThan(0.5));
    // 首个 tick 建立时间基准；实际相位归零发生在 1620 ms。
    // 接缝处的变化应与两侧正常相邻帧相当，而不是用旧扇动的运动幅度设阈值。
    await advance(tester, 540);
    final before = await pixels(tester);
    await advance(tester, 20);
    final tail = await pixels(tester);
    await advance(tester, 20);
    final head = await pixels(tester);
    await advance(tester, 20);
    final after = await pixels(tester);
    final normalStep = (difference(before, tail) + difference(head, after)) / 2;
    expect(difference(tail, head), lessThan(normalStep * 1.5 + 0.02));
    await advance(tester, 600);
    expect(difference(start, await pixels(tester)), lessThan(0.05));
  });

  testWidgets('正面页片从右向左流转', (tester) async {
    await pumpPages(tester);
    await advance(tester, 480);

    // 跟踪中线右侧最近页片的可见边缘，短时间内它应向左移动。
    int nearestRightEdge(Uint8List data) {
      for (var x = 160; x < 320; x++) {
        if (data[(120 * 320 + x) * 4 + 1] > 180) return x;
      }
      fail('应有可见的正面页片');
    }

    final before = nearestRightEdge(await pixels(tester));
    await advance(tester, 120);
    final after = nearestRightEdge(await pixels(tester));
    expect(after, lessThan(before - 1));
  });

  testWidgets('减少动态效果时定格，打开和关闭开关都可恢复', (tester) async {
    disableAnimationsFor(tester);
    await pumpPages(tester);
    final frozen = await pixels(tester);
    await advance(tester, 800);
    expect(await pixels(tester), frozen);
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    await tester.pump();
    await advance(tester, 600);
    expect(difference(frozen, await pixels(tester)), greaterThan(0.2));
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pump();
    final stopped = await pixels(tester);
    await advance(tester, 800);
    expect(await pixels(tester), stopped);
  });

  testWidgets('隐藏时暂停，恢复时保留相位', (tester) async {
    var enabled = true;
    late StateSetter update;
    await pumpPages(
      tester,
      child: StatefulBuilder(
        builder: (_, setState) {
          update = setState;
          return TickerMode(enabled: enabled, child: const FanningPages());
        },
      ),
    );
    await advance(tester, 800);
    update(() => enabled = false);
    await tester.pump();
    final paused = await pixels(tester);
    await tester.pump(const Duration(seconds: 10));
    expect(await pixels(tester), paused);
    update(() => enabled = true);
    await tester.pump();
    expect(await pixels(tester), paused);
    await advance(tester, 600);
    expect(difference(paused, await pixels(tester)), greaterThan(0.2));
  });

  testWidgets('ThinkingView 可选择新动画，文字改变不重播入场，窄窗放大字号不溢出', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(240, 220);
    addTearDown(tester.view.reset);
    var message = '正在构思题目…';
    late StateSetter update;
    await tester.pumpWidget(
      designApp(
        StatefulBuilder(
          builder: (_, setState) {
            update = setState;
            return ThinkingView(message: message, visual: ThinkingVisual.pages);
          },
        ),
        brightness: Brightness.dark,
        textScaler: const TextScaler.linear(1.3),
      ),
    );
    await advance(tester, 600);
    expect(tester.getSize(find.byType(FanningPages)).width, lessThan(280));
    final state = tester.state(find.byType(FanningPages));
    update(() => message = '正在整理题目…');
    await tester.pump();
    await advance(tester, 600);
    expect(tester.state(find.byType(FanningPages)), same(state));
    expect(find.text(message), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
