import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// 前层面板的投影：几层实心形状叠出来（不用模糊），按档位开关。用实际像素的透明度检查。
void main() {
  final boundaryKey = GlobalKey();
  const pad = 60.0;
  const panelWidth = 200.0;
  const panelHeight = 100.0;
  const width = panelWidth + 2 * pad;
  const height = panelHeight + 2 * pad;

  /// 在 [tier] 档下画一块前层面板，返回图上每个像素的透明度（0～255）。
  Future<int Function(int x, int y)> alphas(
    WidgetTester tester,
    PerfTier? tier,
  ) async {
    Widget content = Center(
      child: RepaintBoundary(
        key: boundaryKey,
        child: const Padding(
          padding: EdgeInsets.all(pad),
          child: SizedBox(
            width: panelWidth,
            height: panelHeight,
            child: HubPanel(
              style: HubPanelStyle.overlay,
              child: SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
    if (tier != null) {
      final monitor = FrameBudgetMonitor(initial: tier, locked: true);
      final clock = AmbientClock(monitor: monitor);
      addTearDown(() {
        clock.dispose();
        monitor.dispose();
      });
      content = PerfScope(monitor: monitor, clock: clock, child: content);
    }
    await tester.pumpWidget(designApp(content));
    final bytes = await tester.runAsync(() async {
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    });
    final Uint8List data = bytes!;
    return (int x, int y) => data[(y * width.toInt() + x) * 4 + 3];
  }

  const centerX = width ~/ 2;
  const bottomEdge = (pad + panelHeight) ~/ 1;

  testWidgets('full 档：投影在面板外，向下偏，由近到远逐层变淡，最外面没有', (tester) async {
    final alpha = await alphas(tester, PerfTier.full);
    final near = alpha(centerX, bottomEdge + 3);
    final middle = alpha(centerX, bottomEdge + 16);
    final far = alpha(centerX, bottomEdge + 32);
    expect(near, greaterThan(middle), reason: '近处更浓');
    expect(middle, greaterThan(far), reason: '远处更淡');
    expect(far, greaterThan(0), reason: '偏移 12 + 外扩 32，下方 44 以内都有');
    expect(alpha(centerX, bottomEdge + 52), 0, reason: '超出范围没有');
    // 向下偏：同样的距离，上方比下方淡
    expect(alpha(centerX, pad.toInt() - 3), lessThan(near), reason: '投影向下偏 12');
    // 左右对称
    expect(
      alpha(pad.toInt() - 6, height ~/ 2),
      alpha(width.toInt() - pad.toInt() + 5, height ~/ 2),
      reason: '左右对称',
    );
  });

  testWidgets('lite 档：没有投影，面板外一个像素都不画', (tester) async {
    final alpha = await alphas(tester, PerfTier.lite);
    for (var y = 0; y < height; y++) {
      for (final x in [0, 10, centerX, width.toInt() - 1]) {
        final inside =
            x >= pad &&
            x < pad + panelWidth &&
            y >= pad &&
            y < pad + panelHeight;
        if (!inside) expect(alpha(x, y), 0, reason: '($x, $y) 在面板外');
      }
    }
  });

  testWidgets('没有 PerfScope（预览、测试）按 full 画', (tester) async {
    final alpha = await alphas(tester, null);
    expect(alpha(centerX, bottomEdge + 3), greaterThan(0));
  });
}
