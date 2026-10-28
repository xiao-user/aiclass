import 'dart:typed_data';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// `HubEdgeFade`：某几条边往里渐隐，提示这个方向还有内容可以拖。用实际像素的透明度检查。
void main() {
  final boundaryKey = GlobalKey();
  const side = 200.0;

  Future<void> render(WidgetTester tester, HubEdgeFade fade) =>
      tester.pumpWidget(
        designApp(
          Center(
            child: RepaintBoundary(
              key: boundaryKey,
              child: SizedBox.square(dimension: side, child: fade),
            ),
          ),
        ),
      );

  /// 每个像素的透明度（0～255）。
  Future<int Function(int x, int y)> alphas(WidgetTester tester) async {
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
    return (int x, int y) => data[(y * side.toInt() + x) * 4 + 3];
  }

  const solid = ColoredBox(color: Color(0xFFFFFFFF));

  testWidgets('没有边渐隐：整块不透明', (tester) async {
    await render(tester, const HubEdgeFade(child: solid));
    final alpha = await alphas(tester);
    for (final (x, y) in [(0, 0), (199, 0), (0, 199), (199, 199), (100, 100)]) {
      expect(alpha(x, y), 255, reason: '($x, $y)');
    }
  });

  testWidgets('只有左边渐隐：左边缘透明、往里逐渐不透明，其余三边不变', (tester) async {
    await render(tester, const HubEdgeFade(left: true, child: solid));
    final alpha = await alphas(tester);
    expect(alpha(0, 100), lessThan(12), reason: '最外一列几乎透明');
    expect(alpha(16, 100), inInclusiveRange(90, 170), reason: '渐隐宽 32，中点约一半');
    expect(alpha(40, 100), 255, reason: '渐隐段之外不透明');
    expect(alpha(199, 100), 255, reason: '右边没有渐隐');
    expect(alpha(100, 0), 255, reason: '上边没有渐隐');
    expect(alpha(100, 199), 255, reason: '下边没有渐隐');
  });

  testWidgets('底边和右边一起渐隐：右下角叠加得更透明', (tester) async {
    await render(
      tester,
      const HubEdgeFade(right: true, bottom: true, child: solid),
    );
    final alpha = await alphas(tester);
    expect(alpha(199, 100), lessThan(12));
    expect(alpha(100, 199), lessThan(12));
    expect(alpha(184, 100), inInclusiveRange(90, 170));
    expect(alpha(100, 100), 255);
    expect(alpha(190, 190), lessThan(alpha(190, 100)), reason: '角上两个方向的渐隐相乘');
    expect(alpha(0, 0), 255);
  });

  testWidgets('上边渐隐', (tester) async {
    await render(tester, const HubEdgeFade(top: true, child: solid));
    final alpha = await alphas(tester);
    expect(alpha(100, 0), lessThan(12));
    expect(alpha(100, 60), 255);
    expect(alpha(100, 199), 255);
  });

  testWidgets('渐隐宽度比一半还大：两头最多各占一半，不会越界', (tester) async {
    await render(
      tester,
      const HubEdgeFade(left: true, right: true, extent: 500, child: solid),
    );
    final alpha = await alphas(tester);
    expect(alpha(0, 100), lessThan(12));
    expect(alpha(199, 100), lessThan(12));
    expect(alpha(100, 100), inInclusiveRange(240, 255));
  });

  testWidgets('结构固定：边在拖动中亮起、熄灭，里面的子树不被重建', (tester) async {
    final key = GlobalKey();
    Widget build({required bool left}) => HubEdgeFade(
      left: left,
      child: SizedBox(key: key, width: side, height: side),
    );
    await tester.pumpWidget(designApp(build(left: false)));
    final element = key.currentContext as Element;
    await tester.pumpWidget(designApp(build(left: true)));
    expect(
      identical(key.currentContext, element),
      isTrue,
      reason: '同一个 Element：画布（InteractiveViewer）的手势不会因此中断',
    );
    await tester.pumpWidget(designApp(build(left: false)));
    expect(identical(key.currentContext, element), isTrue);
  });

  /// 当前画面的合成层里有几层遮罩（离屏的 saveLayer）。
  int maskLayers(WidgetTester tester) {
    var count = 0;
    void visit(Layer layer) {
      if (layer is ShaderMaskLayer) count++;
      if (layer is ContainerLayer) {
        for (Layer? c = layer.firstChild; c != null; c = c.nextSibling) {
          visit(c);
        }
      }
    }

    visit(tester.binding.renderViews.first.debugLayer!);
    return count;
  }

  testWidgets('遮罩层数跟着渐隐的方向走：没有渐隐的边零层，一个方向一层，两个方向两层', (tester) async {
    Future<int> layers(HubEdgeFade fade) async {
      await render(tester, fade);
      return maskLayers(tester);
    }

    expect(
      await layers(const HubEdgeFade(child: solid)),
      0,
      reason: '没有渐隐不开离屏层',
    );
    expect(await layers(const HubEdgeFade(left: true, child: solid)), 1);
    expect(
      await layers(const HubEdgeFade(left: true, right: true, child: solid)),
      1,
    );
    expect(await layers(const HubEdgeFade(top: true, child: solid)), 1);
    expect(
      await layers(const HubEdgeFade(left: true, bottom: true, child: solid)),
      2,
    );
    expect(await layers(const HubEdgeFade(child: solid)), 0, reason: '熄灭后层也撤掉');
  });

  testWidgets('平移途中重建但边没变：不重画子树、不新建渐变', (tester) async {
    var paints = 0;
    final probe = CustomPaint(
      painter: _CountingPainter(() => paints++),
      size: const Size.square(side),
    );
    await render(
      tester,
      HubEdgeFade(left: true, child: RepaintBoundary(child: probe)),
    );
    await tester.pump();
    final before = paints;
    // 同样的边再来很多次（拖动的每一帧都会重建一次 HubEdgeFade）
    for (var i = 0; i < 10; i++) {
      await render(
        tester,
        HubEdgeFade(left: true, child: RepaintBoundary(child: probe)),
      );
    }
    expect(paints, before, reason: '边没变，里面（有自己的重绘边界）不重画');
  });
}

class _CountingPainter extends CustomPainter {
  _CountingPainter(this.onPaint);
  final VoidCallback onPaint;

  @override
  void paint(Canvas canvas, Size size) => onPaint();

  @override
  bool shouldRepaint(_CountingPainter old) => false;
}
