import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  group('弹簧', () {
    test('曲线从 0 出发，在 1 结束', () {
      for (final spring in [
        AppSprings.snappy,
        AppSprings.bouncy,
        AppSprings.gentle,
      ]) {
        expect(spring.curve.transform(0), 0);
        expect(spring.curve.transform(1), 1);
      }
    });

    test('回弹幅度：snappy 约 6%，bouncy 约 15%，gentle 几乎不回弹', () {
      expect(AppSprings.snappy.overshoot, inInclusiveRange(0.04, 0.09));
      expect(AppSprings.bouncy.overshoot, inInclusiveRange(0.12, 0.20));
      expect(AppSprings.gentle.overshoot, lessThan(0.02));
    });

    test('稳定时间在合理范围，越软越慢', () {
      for (final spring in [
        AppSprings.snappy,
        AppSprings.bouncy,
        AppSprings.gentle,
      ]) {
        expect(spring.duration.inMilliseconds, inInclusiveRange(150, 1200));
      }
      expect(
        AppSprings.gentle.duration,
        greaterThan(AppSprings.snappy.duration),
      );
    });

    test('bouncy 会冲过 1 再落回', () {
      final values = [
        for (var i = 1; i < 100; i++)
          AppSprings.bouncy.curve.transform(i / 100),
      ];
      expect(values.any((v) => v > 1), isTrue);
      expect(values.last, closeTo(1, 0.01));
    });
  });

  group('按压下沉', () {
    Future<void> pump(WidgetTester tester, {bool enabled = true}) => pumpDesign(
      tester,
      PressDepth(
        enabled: enabled,
        edgeColor: const Color(0xFF123456),
        child: const SizedBox(width: 100, height: 40),
      ),
    );

    Offset childTopLeft(WidgetTester tester) => tester.getTopLeft(
      find
          .descendant(
            of: find.byType(PressDepth),
            matching: find.byType(SizedBox),
          )
          .last,
    );

    testWidgets('始终留出底边的高度', (tester) async {
      await pump(tester);
      expect(
        tester.getSize(find.byType(PressDepth)).height,
        40 + AppSizes.pressDepth,
      );
    });

    testWidgets('按下时下沉一个底边的深度，松手弹回', (tester) async {
      await pump(tester);
      final rest = childTopLeft(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressDepth)) - const Offset(0, 2),
      );
      await tester.pump(); // 动画从下一帧开始计时
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        childTopLeft(tester).dy - rest.dy,
        closeTo(AppSizes.pressDepth, 0.1),
      );
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(childTopLeft(tester).dy - rest.dy, closeTo(0, 0.1));
    });

    testWidgets('放进撑满宽度的列里，本体和底边一样宽（不是缩在左边）', (tester) async {
      await tester.pumpWidget(
        designApp(
          const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PressDepth(
                edgeColor: Color(0xFF123456),
                child: SizedBox(key: Key('child'), height: 40),
              ),
            ],
          ),
        ),
      );
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        tester.getSize(find.byKey(const Key('child'))).width,
        screen.width,
      );
    });

    testWidgets('禁用时不下沉，也没有底边', (tester) async {
      await pump(tester, enabled: false);
      final rest = childTopLeft(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressDepth)) - const Offset(0, 2),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(childTopLeft(tester), rest);
      await gesture.up();
      // 底边是一个带颜色的 DecoratedBox
      final edges = find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == const Color(0xFF123456),
      );
      expect(edges, findsNothing);
    });

    testWidgets('"减少动态效果"时直接到位', (tester) async {
      disableAnimationsFor(tester);
      await pump(tester);
      final rest = childTopLeft(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(PressDepth)) - const Offset(0, 2),
      );
      await tester.pump();
      expect(
        childTopLeft(tester).dy - rest.dy,
        closeTo(AppSizes.pressDepth, 0.1),
      );
      await gesture.up();
    });

    test('底边比本体深', () {
      for (final base in const [
        Color(0xFF3562E8),
        Color(0xFFDDE6FF),
        Color(0xFF17803F),
      ]) {
        expect(
          HSLColor.fromColor(edgeOf(base)).lightness,
          lessThan(HSLColor.fromColor(base).lightness),
        );
      }
    });
  });

  group('抖动', () {
    testWidgets('trigger 加一就抖一次，之后回到原位', (tester) async {
      Widget build(int trigger) => designApp(
        Center(
          child: Shake(
            trigger: trigger,
            child: const SizedBox(key: Key('box'), width: 50, height: 50),
          ),
        ),
      );
      await tester.pumpWidget(build(0));
      final rest = tester.getTopLeft(find.byKey(const Key('box')));
      await tester.pumpWidget(build(1));
      // 衰减的正弦在 50 ms 时恰好过零，取 30 ms
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(find.byKey(const Key('box'))), isNot(rest));
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.getTopLeft(find.byKey(const Key('box'))), rest);
    });

    testWidgets('"减少动态效果"时不抖', (tester) async {
      disableAnimationsFor(tester);
      Widget build(int trigger) => designApp(
        Center(
          child: Shake(
            trigger: trigger,
            child: const SizedBox(key: Key('box'), width: 50, height: 50),
          ),
        ),
      );
      await tester.pumpWidget(build(0));
      final rest = tester.getTopLeft(find.byKey(const Key('box')));
      await tester.pumpWidget(build(1));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getTopLeft(find.byKey(const Key('box'))), rest);
    });
  });

  group('数字滚动', () {
    testWidgets('从起点滚到终点，最后停在终点', (tester) async {
      await tester.pumpWidget(
        designApp(
          Center(
            child: CountUp(value: 80, from: 20, format: (v) => '${v.round()}%'),
          ),
        ),
      );
      expect(find.text('20%'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('20%'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('80%'), findsOneWidget);
    });

    testWidgets('"减少动态效果"时直接显示终点', (tester) async {
      disableAnimationsFor(tester);
      await tester.pumpWidget(
        designApp(
          Center(
            child: CountUp(value: 80, from: 20, format: (v) => '${v.round()}%'),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('80%'), findsOneWidget);
    });
  });

  group('入场', () {
    testWidgets('错开入场：后面的晚开始，最后都到位', (tester) async {
      await tester.pumpWidget(
        designApp(
          Column(
            children: [
              for (var i = 0; i < 3; i++)
                StaggerIn(
                  index: i,
                  child: SizedBox(key: Key('item$i'), width: 50, height: 20),
                ),
            ],
          ),
        ),
      );
      double opacityOf(int i) => tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.byKey(Key('item$i')),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacityOf(0), greaterThan(opacityOf(2)));
      await tester.pump(const Duration(seconds: 2));
      for (var i = 0; i < 3; i++) {
        expect(opacityOf(i), 1);
      }
    });

    testWidgets('弹出：回弹之后落在原大小', (tester) async {
      await tester.pumpWidget(
        designApp(
          const Center(
            child: PopIn(
              child: SizedBox(key: Key('pop'), width: 40, height: 40),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      final mid = tester.getSize(find.byKey(const Key('pop')));
      expect(mid, const Size(40, 40)); // 布局大小不变，变的是绘制
      await tester.pump(const Duration(seconds: 2));
      final scale = tester
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byKey(const Key('pop')),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .getMaxScaleOnAxis();
      expect(scale, closeTo(1, 0.001));
    });
  });

  group('入场：play 为 false 时不重播', () {
    double opacityOf(WidgetTester tester, Key key) => tester
        .widget<Opacity>(
          find
              .ancestor(of: find.byKey(key), matching: find.byType(Opacity))
              .first,
        )
        .opacity;

    testWidgets('StaggerIn：第一帧就在终点（恢复出来的内容直接显示）', (tester) async {
      await tester.pumpWidget(
        designApp(
          const StaggerIn(
            index: 3,
            play: false,
            child: SizedBox(key: Key('item'), width: 50, height: 20),
          ),
        ),
      );
      expect(opacityOf(tester, const Key('item')), 1);
      final offset = tester
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byKey(const Key('item')),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .getTranslation();
      expect(offset.y, 0);
    });

    testWidgets('PopIn：第一帧就是原大小', (tester) async {
      await tester.pumpWidget(
        designApp(
          const Center(
            child: PopIn(
              play: false,
              child: SizedBox(key: Key('pop'), width: 40, height: 40),
            ),
          ),
        ),
      );
      expect(opacityOf(tester, const Key('pop')), 1);
      final scale = tester
          .widget<Transform>(
            find
                .ancestor(
                  of: find.byKey(const Key('pop')),
                  matching: find.byType(Transform),
                )
                .first,
          )
          .transform
          .getMaxScaleOnAxis();
      expect(scale, 1);
    });

    testWidgets('只在第一次构建时看 play：之后改成 true 也不会补播', (tester) async {
      Widget build(bool play) => designApp(
        StaggerIn(
          index: 0,
          play: play,
          child: const SizedBox(key: Key('item'), width: 50, height: 20),
        ),
      );
      await tester.pumpWidget(build(false));
      await tester.pumpWidget(build(true));
      expect(opacityOf(tester, const Key('item')), 1);
      await tester.pump(const Duration(milliseconds: 100));
      expect(opacityOf(tester, const Key('item')), 1);
    });

    testWidgets('play 为 true（默认）时仍然从透明开始', (tester) async {
      await tester.pumpWidget(
        designApp(
          const StaggerIn(
            index: 0,
            child: SizedBox(key: Key('item'), width: 50, height: 20),
          ),
        ),
      );
      expect(opacityOf(tester, const Key('item')), 0);
      await tester.pump(const Duration(milliseconds: 1)); // 延迟到点，开始动画
      await tester.pump(const Duration(seconds: 2));
      expect(opacityOf(tester, const Key('item')), 1);
    });
  });

  group('彩纸', () {
    testWidgets('爆开之后会落尽；不挡点击', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        designApp(
          Stack(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const SizedBox.expand(),
              ),
              const ConfettiBurst(),
            ],
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tapAt(const Offset(100, 100));
      expect(taps, 1);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(ConfettiBurst), findsOneWidget);
    });

    testWidgets('"减少动态效果"时什么也不画', (tester) async {
      disableAnimationsFor(tester);
      await tester.pumpWidget(designApp(const ConfettiBurst()));
      expect(
        find.descendant(
          of: find.byType(ConfettiBurst),
          matching: find.byType(CustomPaint),
        ),
        findsNothing,
      );
    });
  });
}
