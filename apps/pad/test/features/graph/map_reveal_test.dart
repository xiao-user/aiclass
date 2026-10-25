import 'package:aiclass_pad/features/graph/presentation/widgets/map_bounds.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/map_reveal.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// 选中的节点被前层面板盖住时，画布平移把它带出来（只平移，不动缩放）。
void main() {
  group('revealShift：把节点带进可见区需要平移多少', () {
    const visible = Rect.fromLTRB(0, 0, 600, 400);

    test('已经完全在里面：不用动', () {
      expect(
        revealShift(const Rect.fromLTRB(100, 100, 200, 140), visible),
        Offset.zero,
      );
    });

    test('右边被盖住：向左移到刚好露出；左边在视口外：向右移', () {
      expect(
        revealShift(const Rect.fromLTRB(650, 100, 750, 140), visible),
        const Offset(-150, 0),
      );
      expect(
        revealShift(const Rect.fromLTRB(-50, 100, 50, 140), visible),
        const Offset(50, 0),
      );
    });

    test('上下同理，横竖可以同时移', () {
      expect(
        revealShift(const Rect.fromLTRB(100, -30, 200, 10), visible),
        const Offset(0, 30),
      );
      expect(
        revealShift(const Rect.fromLTRB(100, 380, 200, 420), visible),
        const Offset(0, -20),
      );
      expect(
        revealShift(const Rect.fromLTRB(650, 380, 750, 420), visible),
        const Offset(-150, -20),
      );
    });

    test('比可见区还大：放不下整个，起点（左上角）对准可见区的起点，不居中', () {
      // 宽 950 > 600：左边在 150，移到 0；头看得见，剩下的拖着看
      expect(
        revealShift(const Rect.fromLTRB(150, 100, 1100, 140), visible),
        const Offset(-150, 0),
      );
      // 已经起点对齐的就不动；起点在视口外的拉回来
      expect(
        revealShift(const Rect.fromLTRB(0, 100, 800, 140), visible),
        Offset.zero,
      );
      expect(
        revealShift(const Rect.fromLTRB(-80, 100, 900, 140), visible),
        const Offset(80, 0),
      );
      // 竖向同理（一章下面的细则比可见区还高）
      expect(
        revealShift(const Rect.fromLTRB(100, -100, 200, 700), visible),
        const Offset(0, 100),
      );
    });
  });

  group('fitScale / fitOffset：把一块区域放进可见区', () {
    const visible = Rect.fromLTRB(8, 8, 508, 408);

    test('缩放刚好放下区域（宽高取小的），夹在上下限之间', () {
      expect(
        fitScale(
          region: const Rect.fromLTWH(0, 0, 1000, 400),
          visible: visible.size,
          minScale: 0.2,
          maxScale: 1,
        ),
        0.5,
      );
      expect(
        fitScale(
          region: const Rect.fromLTWH(0, 0, 100, 100),
          visible: visible.size,
          minScale: 0.2,
          maxScale: 1,
        ),
        1,
        reason: '小区域不放大',
      );
      expect(
        fitScale(
          region: const Rect.fromLTWH(0, 0, 4000, 400),
          visible: visible.size,
          minScale: 0.55,
          maxScale: 1,
        ),
        0.55,
        reason: '再小字就看不清了：到下限为止',
      );
    });

    test('放得下的方向居中', () {
      // 区域 (100, 100)～(300, 200)，缩放 1，可见区中心 (258, 208)，区域中心 (200, 150)
      expect(
        fitOffset(
          region: const Rect.fromLTRB(100, 100, 300, 200),
          visible: visible,
          scale: 1,
        ),
        const Offset(58, 58),
      );
    });

    test('放不下的方向起点对齐，另一个方向仍居中', () {
      // 宽 1000 × 0.5 = 500 刚好放下，居中；高 1600 × 0.5 = 800 > 400，顶对齐可见区顶
      expect(
        fitOffset(
          region: const Rect.fromLTRB(100, 200, 1100, 1800),
          visible: visible,
          scale: 0.5,
        ),
        const Offset(8 - 50, 8 - 100),
      );
    });

    test('keep（链的起点）在放不下的方向上一定看得见', () {
      const region = Rect.fromLTRB(0, 0, 200, 2000);
      // 起点在区域最下面：先顶对齐，起点落在可见区外，再把它带进来
      const keep = Rect.fromLTRB(0, 1900, 200, 2000);
      final offset = fitOffset(
        region: region,
        visible: visible,
        scale: 0.5,
        keep: keep,
      );
      expect(offset.dy + keep.bottom * 0.5, lessThanOrEqualTo(visible.bottom));
      expect(offset.dy + keep.top * 0.5, greaterThanOrEqualTo(visible.top));
      // 起点本来就在顶部：不用动，仍是顶对齐
      expect(
        fitOffset(
          region: region,
          visible: visible,
          scale: 0.5,
          keep: const Rect.fromLTRB(0, 0, 200, 100),
        ).dy,
        visible.top,
      );
    });

    test('keep 自己就比可见区大：宁可终点出去，起点也要看得见', () {
      // 缩放 0.5 后 keep 高 500，可见区只有 400：对齐终点会把起点带出可见区
      const keep = Rect.fromLTRB(0, 1000, 200, 2000);
      final offset = fitOffset(
        region: const Rect.fromLTRB(0, 0, 200, 2000),
        visible: visible,
        scale: 0.5,
        keep: keep,
      );
      expect(offset.dy + keep.top * 0.5, visible.top);
    });
  });

  group('MapReveal', () {
    const visible = Rect.fromLTRB(0, 0, 600, 400);

    /// 平移 (100, 50)、缩小到 0.5 的画布：缩小的画布最容易把缩放弄丢（z 轴的 1 会盖过去）。
    TransformationController shrunk() => TransformationController(
      Matrix4.identity()
        ..translateByDouble(100, 50, 0, 1)
        ..scaleByDouble(0.5, 0.5, 1, 1),
    );

    testWidgets('只平移，不改缩放（缩小的画布缩放还是原来的）', (tester) async {
      final transform = shrunk();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });

      // 节点在画布 (1000, 100)，缩放后在视口 x = 100 + 1000 × 0.5 = 600 … 650：右边出了 50
      reveal.reveal(
        node: const Rect.fromLTWH(1000, 100, 100, 40),
        visible: visible,
        duration: Duration.zero,
      );
      final m = transform.value.storage;
      expect(m[0], 0.5);
      expect(m[5], 0.5);
      expect(m[12], 50);
      expect(m[13], 50, reason: '竖向本来就在里面，不动');
    });

    testWidgets('已经露出来：画布不动', (tester) async {
      final transform = shrunk();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });
      final before = transform.value.clone();
      reveal.reveal(
        node: const Rect.fromLTWH(200, 100, 100, 40),
        visible: visible,
        duration: const Duration(milliseconds: 250),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(transform.value, before);
    });

    testWidgets('带动画：走到一半在中间，走完到位，缩放始终不变', (tester) async {
      final transform = shrunk();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });
      reveal.reveal(
        node: const Rect.fromLTWH(1000, 100, 100, 40),
        visible: visible,
        duration: const Duration(milliseconds: 250),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final mid = transform.value.storage;
      expect(mid[12], inExclusiveRange(50, 100));
      expect(mid[0], 0.5);

      await tester.pump(const Duration(milliseconds: 300));
      final end = transform.value.storage;
      expect(end[12], closeTo(50, 1e-6));
      expect(end[13], 50);
      expect(end[0], 0.5);
    });

    testWidgets('手指碰到画布（cancel）：动画停在当前位置，之后不再动', (tester) async {
      final transform = shrunk();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });
      reveal.reveal(
        node: const Rect.fromLTWH(1000, 100, 100, 40),
        visible: visible,
        duration: const Duration(milliseconds: 250),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      reveal.cancel();
      final stopped = transform.value.storage[12];
      await tester.pump(const Duration(milliseconds: 300));
      expect(transform.value.storage[12], stopped);
    });

    testWidgets('一个动画没走完又来一个：新的从当前位置接着走，不叠加', (tester) async {
      final transform = shrunk();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });
      reveal.reveal(
        node: const Rect.fromLTWH(1000, 100, 100, 40),
        visible: visible,
        duration: const Duration(milliseconds: 250),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // 换一个更靠右的节点：目标是让它露出来
      reveal.reveal(
        node: const Rect.fromLTWH(1200, 100, 100, 40),
        visible: visible,
        duration: const Duration(milliseconds: 250),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // 缩放后节点右边 = dx + 1300 × 0.5 = 600 → dx = -50
      expect(transform.value.storage[12], closeTo(-50, 1e-6));
      expect(transform.value.storage[0], 0.5);
    });
  });

  group('MapReveal.fit：缩放和平移一起走', () {
    const visible = Rect.fromLTRB(8, 8, 608, 408);
    const region = Rect.fromLTRB(0, 0, 1200, 400);

    testWidgets('零时长：直接到位，缩放刚好放下区域', (tester) async {
      final transform = TransformationController();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });
      reveal.fit(
        region: region,
        visible: visible,
        duration: Duration.zero,
        minScale: 0.3,
        maxScale: 1,
      );
      final m = transform.value.storage;
      expect(m[0], 0.5, reason: '600 宽的可见区放 1200 宽的区域');
      expect(m[5], 0.5);
      expect(m[12], 8, reason: '宽度刚好放满，左边对着可见区的左边');
      expect(m[13], 8 + (400 - 400 * 0.5) / 2, reason: '高度放得下，居中');
    });

    testWidgets('带动画：缩放和平移都从当前值走到目标，途中在两者之间', (tester) async {
      final transform = TransformationController();
      final reveal = MapReveal(vsync: tester, transform: transform);
      addTearDown(() {
        reveal.dispose();
        transform.dispose();
      });
      reveal.fit(
        region: region,
        visible: visible,
        duration: const Duration(milliseconds: 400),
        minScale: 0.3,
        maxScale: 1,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      final mid = transform.value.storage;
      expect(mid[0], inExclusiveRange(0.5, 1));
      await tester.pump(const Duration(milliseconds: 500));
      final end = transform.value.storage;
      expect(end[0], closeTo(0.5, 1e-9));
      expect(end[12], closeTo(8, 1e-9));
      expect(end[13], closeTo(8 + 100, 1e-9));
    });

    testWidgets('带范围：目标平移先夹进范围里，画布不会被带出地图', (tester) async {
      final transform = TransformationController();
      final bounds = MapBounds(transform: transform)
        ..content = const Size(1200, 400)
        ..viewport = const Size(616, 416);
      final reveal = MapReveal(
        vsync: tester,
        transform: transform,
        bounds: bounds,
      );
      addTearDown(() {
        reveal.dispose();
        bounds.dispose();
        transform.dispose();
      });
      // 区域在地图最右边 200 宽：缩放 1（小区域不放大），居中需要平移 −792，但地图只能拖到 616 − 1200 − 空白
      reveal.fit(
        region: const Rect.fromLTRB(1000, 0, 1200, 400),
        visible: visible,
        duration: Duration.zero,
        minScale: 0.3,
        maxScale: 1,
      );
      final m = transform.value.storage;
      expect(m[0], 1);
      expect(m[12], 616 - 1200 - MapBounds.margin);
    });
  });

  group('MapReveal 带范围（MapBounds）', () {
    const m = MapBounds.margin;
    const scale = 0.5;

    /// 地图 2000 × 1000，视口 600 × 400，缩放 0.5：地图（连空白）比视口大，
    /// 平移的范围是 x ∈ [600 − 1000 − m × 0.5, m × 0.5]、y ∈ [400 − 500 − m × 0.5, m × 0.5]。
    const lowX = 600 - 2000 * scale - m * scale;

    ({TransformationController transform, MapBounds bounds, MapReveal reveal})
    setUp(WidgetTester tester, {double obscuredRight = 0, double dx = 0}) {
      final transform = TransformationController(
        Matrix4.identity()
          ..translateByDouble(dx, 0, 0, 1)
          ..scaleByDouble(scale, scale, 1, 1),
      );
      final bounds = MapBounds(transform: transform)
        ..content = const Size(2000, 1000)
        ..viewport = const Size(600, 400)
        ..obscuredRight = obscuredRight;
      final reveal = MapReveal(
        vsync: tester,
        transform: transform,
        bounds: bounds,
      );
      addTearDown(() {
        reveal.dispose();
        bounds.dispose();
        transform.dispose();
      });
      return (transform: transform, bounds: bounds, reveal: reveal);
    }

    testWidgets('目标位置先夹进范围：节点再靠右，画布也只走到范围的边上', (tester) async {
      final t = setUp(tester);
      // 节点在画布最右边 (1950, 100)，要带进一个只有 100 宽的可见区：需要的平移远超范围
      t.reveal.reveal(
        node: const Rect.fromLTWH(1950, 100, 50, 40),
        visible: const Rect.fromLTRB(0, 0, 100, 400),
        duration: Duration.zero,
      );
      expect(t.transform.value.storage[12], lowX);
      expect(t.transform.value.storage[0], scale);
    });

    testWidgets('详情面板叠着（obscuredRight）：同样的平移能走得更远', (tester) async {
      final t = setUp(tester, obscuredRight: 412);
      t.reveal.reveal(
        node: const Rect.fromLTWH(1950, 100, 50, 40),
        visible: const Rect.fromLTRB(0, 0, 100, 400),
        duration: Duration.zero,
      );
      expect(t.transform.value.storage[12], lowX - 412);
    });

    testWidgets('带动画：每一帧都在起点和夹好的目标之间，走完到位', (tester) async {
      final t = setUp(tester);
      t.reveal.reveal(
        node: const Rect.fromLTWH(1950, 100, 50, 40),
        visible: const Rect.fromLTRB(0, 0, 100, 400),
        duration: const Duration(milliseconds: 250),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(t.transform.value.storage[12], inExclusiveRange(lowX, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(t.transform.value.storage[12], closeTo(lowX, 1e-6));
    });

    testWidgets('settle：面板收起后，范围外的位置平滑回到范围里（不是第一帧就跳）', (tester) async {
      // 面板在时画布被带到 lowX − 412；收起（obscuredRight 归零）后这个位置在范围外
      final t = setUp(tester, obscuredRight: 412);
      t.transform.value = Matrix4.identity()
        ..translateByDouble(lowX - 412, 0, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
      expect(t.transform.value.storage[12], lowX - 412, reason: '面板在时这里在范围里');
      t.bounds.obscuredRight = 0;

      t.reveal.settle(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final mid = t.transform.value.storage;
      expect(mid[12], inExclusiveRange(lowX - 412, lowX), reason: '走到一半在中间');
      expect(mid[0], scale);

      await tester.pump(const Duration(milliseconds: 300));
      expect(t.transform.value.storage[12], closeTo(lowX, 1e-6));
      expect(t.transform.value.storage[0], scale);
      // 回到范围里之后，范围照常起作用
      t.transform.value = Matrix4.identity()
        ..translateByDouble(lowX - 100, 0, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
      expect(t.transform.value.storage[12], lowX);
    });

    testWidgets('settle：本来就在范围里：画布不动，也没有动画', (tester) async {
      final t = setUp(tester, dx: -100);
      final before = t.transform.value.clone();
      var notified = 0;
      t.transform.addListener(() => notified++);
      t.reveal.settle(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(t.transform.value, before);
      expect(notified, 0);
    });

    testWidgets('settle 走到一半手指碰到画布（cancel）：停在当前位置', (tester) async {
      final t = setUp(tester, obscuredRight: 412);
      t.transform.value = Matrix4.identity()
        ..translateByDouble(lowX - 412, 0, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
      t.bounds.obscuredRight = 0;
      t.reveal.settle(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      t.reveal.cancel();
      final stopped = t.transform.value.storage[12];
      await tester.pump(const Duration(milliseconds: 300));
      expect(t.transform.value.storage[12], stopped);
    });
  });
}
