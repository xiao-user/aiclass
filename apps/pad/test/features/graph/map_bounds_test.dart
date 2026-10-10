import 'package:aiclass_pad/features/graph/presentation/widgets/map_bounds.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 地图画布平移缩放的范围：地图比窗口大时视口不越过它四周的空白；比窗口小时整张地图不拖出窗口；
/// 两种情形首尾相接，所以刚适配好（居中）的位置总在范围里，轻轻拖一下、缩放一下不会跳位置。
void main() {
  const m = MapBounds.margin;

  /// 缩放 [scale]、平移 (dx, dy) 的矩阵（z 轴的缩放是 1，和画布里的写法一致）。
  Matrix4 matrix(double dx, double dy, [double scale = 1]) => Matrix4.identity()
    ..translateByDouble(dx, dy, 0, 1)
    ..scaleByDouble(scale, scale, 1, 1);

  MapBounds boundsOf(
    WidgetTester tester, {
    required Size content,
    required Size viewport,
    double obscuredRight = 0,
    Matrix4? initial,
  }) {
    final transform = TransformationController(initial);
    final bounds = MapBounds(transform: transform)
      ..content = content
      ..viewport = viewport
      ..obscuredRight = obscuredRight;
    addTearDown(() {
      bounds.dispose();
      transform.dispose();
    });
    return bounds;
  }

  group('clampOffset：每个方向上的范围', () {
    testWidgets('地图比窗口大：视口不能越过地图四周的空白', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(1000, 800),
        viewport: const Size(400, 300),
      );
      // x ∈ [400 − 1000 − m, m]，y ∈ [300 − 800 − m, m]
      expect(
        b.clampOffset(const Offset(-5000, -5000), 1),
        const Offset(400 - 1000 - m, 300 - 800 - m),
      );
      expect(b.clampOffset(const Offset(5000, 5000), 1), const Offset(m, m));
      expect(
        b.clampOffset(const Offset(-100, -200), 1),
        const Offset(-100, -200),
        reason: '在范围里：原样',
      );
    });

    testWidgets('地图比窗口小：整张地图（连空白）不能拖出窗口', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(300, 200),
        viewport: const Size(1000, 600),
      );
      // x ∈ [m, 1000 − 300 − m]，y ∈ [m, 600 − 200 − m]
      expect(b.clampOffset(const Offset(-5000, -5000), 1), const Offset(m, m));
      expect(
        b.clampOffset(const Offset(5000, 5000), 1),
        const Offset(1000 - 300 - m, 600 - 200 - m),
      );
      // 居中的位置在范围里，正好是两端的中点
      expect(
        b.clampOffset(const Offset((1000 - 300) / 2, (600 - 200) / 2), 1),
        const Offset((1000 - 300) / 2, (600 - 200) / 2),
      );
    });

    testWidgets('空白和地图一起随缩放变', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(300, 200),
        viewport: const Size(1000, 600),
      );
      const s = 0.5;
      expect(
        b.clampOffset(const Offset(-5000, -5000), s),
        const Offset(m * s, m * s),
      );
      expect(
        b.clampOffset(const Offset(5000, 5000), s),
        const Offset(1000 - 300 * s - m * s, 600 - 200 * s - m * s),
      );
    });

    testWidgets('两种情形首尾相接：地图（连空白）正好和窗口一样大时，范围收成一个点', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(1000 - 2 * m, 600 - 2 * m),
        viewport: const Size(1000, 600),
      );
      expect(b.clampOffset(const Offset(-5000, -5000), 1), const Offset(m, m));
      expect(b.clampOffset(const Offset(5000, 5000), 1), const Offset(m, m));
    });

    testWidgets('适配好的居中位置，在各种大小的地图、窗口、缩放下都在范围里（不会一碰就被挪走）', (tester) async {
      for (final content in const [
        Size(300, 200),
        Size(1234, 1025),
        Size(1448, 3000),
        Size(2000, 400),
      ]) {
        for (final viewport in const [
          Size(1116, 408),
          Size(756, 720),
          Size(1936, 588),
          Size(400, 300),
        ]) {
          for (final scale in const [0.35, 0.5, 0.77, 1.0, 2.0]) {
            final b = boundsOf(tester, content: content, viewport: viewport);
            final centered = Offset(
              (viewport.width - content.width * scale) / 2,
              (viewport.height - content.height * scale) / 2,
            );
            final clamped = b.clampOffset(centered, scale);
            final reason = '$content / $viewport / $scale';
            expect(clamped.dx, closeTo(centered.dx, 1e-9), reason: reason);
            expect(clamped.dy, closeTo(centered.dy, 1e-9), reason: reason);
          }
        }
      }
    });

    testWidgets('详情面板叠着：横向往左多放行一个面板宽，竖向和右边不变', (tester) async {
      const panel = 412.0;
      final big = boundsOf(
        tester,
        content: const Size(1000, 800),
        viewport: const Size(400, 300),
        obscuredRight: panel,
      );
      expect(
        big.clampOffset(const Offset(-5000, -5000), 1),
        const Offset(400 - 1000 - m - panel, 300 - 800 - m),
      );
      expect(big.clampOffset(const Offset(5000, 5000), 1), const Offset(m, m));

      final small = boundsOf(
        tester,
        content: const Size(300, 200),
        viewport: const Size(1000, 600),
        obscuredRight: panel,
      );
      expect(
        small.clampOffset(const Offset(-5000, -5000), 1),
        const Offset(m - panel, m),
      );
      expect(
        small.clampOffset(const Offset(5000, 5000), 1),
        const Offset(1000 - 300 - m, 600 - 200 - m),
      );
    });

    testWidgets('还没量过（视口或地图是空的）、缩放不对：原样返回，不乱夹', (tester) async {
      final unmeasured = boundsOf(
        tester,
        content: Size.zero,
        viewport: const Size(400, 300),
      );
      expect(
        unmeasured.clampOffset(const Offset(-9000, 9000), 1),
        const Offset(-9000, 9000),
      );
      final noViewport = boundsOf(
        tester,
        content: const Size(100, 100),
        viewport: Size.zero,
      );
      expect(
        noViewport.clampOffset(const Offset(-9000, 9000), 1),
        const Offset(-9000, 9000),
      );
      final b = boundsOf(
        tester,
        content: const Size(100, 100),
        viewport: const Size(400, 300),
      );
      expect(
        b.clampOffset(const Offset(-9000, 9000), 0),
        const Offset(-9000, 9000),
      );
    });
  });

  group('监听画布的矩阵：每次变化后把平移夹回范围里，缩放不动', () {
    testWidgets('拖出范围：平移被夹回来，缩放（含缩小的画布）不变', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(1000, 800),
        viewport: const Size(400, 300),
        initial: matrix(0, 0, 0.5),
      );
      b.transform.value = matrix(-5000, 5000, 0.5);
      final s = b.transform.value.storage;
      expect(s[12], 400 - 1000 * 0.5 - m * 0.5);
      expect(s[13], m * 0.5);
      expect(s[0], 0.5);
      expect(s[5], 0.5);
      expect(s[10], 1, reason: 'z 轴的缩放没被动');
    });

    testWidgets('在范围里：一次通知，矩阵原样', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(1000, 800),
        viewport: const Size(400, 300),
        initial: matrix(0, 0),
      );
      var notified = 0;
      b.transform.addListener(() => notified++);
      final inside = matrix(-100, -50);
      b.transform.value = inside;
      expect(b.transform.value, inside);
      expect(notified, 1);
    });

    testWidgets('setUnclamped 这一次不夹；下一次普通的写入照常夹', (tester) async {
      final b = boundsOf(
        tester,
        content: const Size(1000, 800),
        viewport: const Size(400, 300),
        initial: matrix(0, 0),
      );
      b.setUnclamped(matrix(-5000, 0));
      expect(b.transform.value.storage[12], -5000);
      b.transform.value = matrix(-4999, 0);
      expect(b.transform.value.storage[12], 400 - 1000 - m);
    });

    testWidgets('dispose 之后不再夹', (tester) async {
      final transform = TransformationController(matrix(0, 0));
      final b = MapBounds(transform: transform)
        ..content = const Size(1000, 800)
        ..viewport = const Size(400, 300);
      b.dispose();
      transform.value = matrix(-5000, 0);
      expect(transform.value.storage[12], -5000);
      transform.dispose();
    });
  });
}
