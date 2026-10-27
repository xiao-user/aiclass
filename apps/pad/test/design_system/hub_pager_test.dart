import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// 枢纽页的翻页容器（docs/product/06-hub-style.md 第 6.1 节）：手指带着页面走，松手翻到相邻页，
/// 两头有橡皮筋，登记过的区域（图谱画布）里的拖动不翻页，点坞隔着几页时中间的页不闪过。
class _Recorded implements FeedbackSink {
  final events = <FeedbackEvent>[];

  @override
  void fire(FeedbackEvent event) => events.add(event);
}

/// 五页的外壳：路由由自己的 [index] 代替，翻页松手时和真的路由一样被通知。
class _Host extends StatefulWidget {
  const _Host({
    required this.controller,
    required this.changes,
    this.initial = 0,
    this.lockTopOfFirst = false,
  });

  final HubPagerController controller;
  final List<int> changes;
  final int initial;

  /// 第一页的上半屏放一块 [HubSwipeLock]。
  final bool lockTopOfFirst;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late int index = widget.initial;

  /// 路由从外面变了（点坞）。
  void jumpTo(int i) => setState(() => index = i);

  Widget _page(int i) {
    if (i == 0 && widget.lockTopOfFirst) {
      return const Column(
        children: [
          Expanded(
            child: HubSwipeLock(child: Center(child: Text('页 0 锁定区'))),
          ),
          Expanded(child: Center(child: Text('页 0'))),
        ],
      );
    }
    return Center(child: Text('页 $i'));
  }

  @override
  Widget build(BuildContext context) {
    return HubPagerScope(
      controller: widget.controller,
      child: HubPager(
        currentIndex: index,
        onChanged: (i) {
          widget.changes.add(i);
          setState(() => index = i);
        },
        children: [for (var i = 0; i < 5; i++) _page(i)],
      ),
    );
  }
}

void main() {
  late HubPagerController controller;
  late List<int> changes;
  late _Recorded feedback;

  Future<_HostState> pumpPager(
    WidgetTester tester, {
    int initial = 0,
    bool lockTopOfFirst = false,
  }) async {
    tester.view
      ..physicalSize = const Size(1180, 820)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    controller = HubPagerController(initial.toDouble());
    addTearDown(controller.dispose);
    changes = [];
    feedback = _Recorded();
    await tester.pumpWidget(
      designApp(
        AppFeedbackScope(
          sink: feedback,
          child: _Host(
            controller: controller,
            changes: changes,
            initial: initial,
            lockTopOfFirst: lockTopOfFirst,
          ),
        ),
      ),
    );
    return tester.state<_HostState>(find.byType(_Host));
  }

  group('松手', () {
    for (final drag in [-700.0, 700.0, -300.0, 300.0]) {
      testWidgets('拖动 $drag：800ms 轻微过冲回弹，不露出第三页', (tester) async {
        await pumpPager(tester, initial: 2);
        await tester.drag(find.byType(HubPager), Offset(drag, 0));
        final start = controller.position.value;
        final target = drag.abs() > 590 ? (drag < 0 ? 3 : 1) : 2;
        final direction = (target - start).sign;
        final pages = {2, drag < 0 ? 3 : 1};
        await tester.pump();
        var overshot = false;
        for (var elapsed = 50; elapsed <= 750; elapsed += 50) {
          await tester.pump(const Duration(milliseconds: 50));
          final beyond = (controller.position.value - target) * direction;
          overshot = overshot || beyond > 0;
          expect(beyond, lessThan((target - start).abs() * 0.08));
          for (var i = 0; i < 5; i++) {
            if (!pages.contains(i)) {
              expect(find.text('页 $i'), findsNothing);
            }
          }
        }
        expect(overshot, isTrue);
        expect(tester.hasRunningAnimations, isTrue);
        await tester.pump(const Duration(milliseconds: 50));
        expect(controller.position.value, target.toDouble());
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.hasRunningAnimations, isFalse);
        expect(changes, target == 2 ? isEmpty : [target]);
      });
    }

    testWidgets('拖过一半：翻到下一页，通知一次、发一次 tab 反馈，位置落在整数', (tester) async {
      await pumpPager(tester);
      await tester.drag(find.byType(HubPager), const Offset(-700, 0));
      await tester.pumpAndSettle();
      expect(changes, [1]);
      expect(controller.position.value, 1.0);
      expect(feedback.events, [FeedbackEvent.tab]);
      expect(find.text('页 1'), findsOneWidget);
      expect(find.text('页 0'), findsNothing);
    });

    testWidgets('往右拖回上一页', (tester) async {
      await pumpPager(tester, initial: 2);
      await tester.drag(find.byType(HubPager), const Offset(700, 0));
      await tester.pumpAndSettle();
      expect(changes, [1]);
      expect(controller.position.value, 1.0);
    });

    testWidgets('没拖到一半、也不快：弹回原来的页，不通知、不发声', (tester) async {
      await pumpPager(tester);
      await tester.drag(find.byType(HubPager), const Offset(-300, 0));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(controller.position.value, 0.0);
      expect(feedback.events, isEmpty);
      expect(find.text('页 0'), findsOneWidget);
    });

    testWidgets('快划：拖得不远但速度够，翻到下一页', (tester) async {
      await pumpPager(tester);
      await tester.fling(
        find.byType(HubPager),
        const Offset(-200, 0),
        HubPager.flingVelocity * 2,
      );
      await tester.pumpAndSettle();
      expect(changes, [1]);
      expect(controller.position.value, 1.0);
    });

    testWidgets('一次只翻一页：拖了好几页的距离也只到相邻的一页', (tester) async {
      await pumpPager(tester, initial: 1);
      await tester.drag(find.byType(HubPager), const Offset(-2400, 0));
      await tester.pumpAndSettle();
      expect(changes, [2]);
      expect(controller.position.value, 2.0);
    });

    testWidgets('手指还没抬起时不通知：页面跟着手走，松手才切换', (tester) async {
      await pumpPager(tester);
      final gesture = await tester.startGesture(const Offset(600, 400));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-600, 0));
      await tester.pump();
      expect(changes, isEmpty);
      // 手指走了 630，页宽 1180
      expect(controller.position.value, closeTo(630 / 1180, 0.05));
      // 两页同时露出来
      expect(find.text('页 0'), findsOneWidget);
      expect(find.text('页 1'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(changes, [1]);
    });
  });

  group('两头的橡皮筋', () {
    testWidgets('第一页再往右拖：露出的空白有上限，松手回到第一页，不通知', (tester) async {
      await pumpPager(tester);
      final gesture = await tester.startGesture(const Offset(600, 400));
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(900, 0));
      await tester.pump();
      expect(controller.position.value, lessThan(0));
      expect(
        controller.position.value,
        greaterThanOrEqualTo(-HubPager.overscrollLimit),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.position.value, 0.0);
      expect(changes, isEmpty);
      expect(feedback.events, isEmpty);
    });

    testWidgets('最后一页再往左拖同理', (tester) async {
      await pumpPager(tester, initial: 4);
      final gesture = await tester.startGesture(const Offset(600, 400));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-900, 0));
      await tester.pump();
      expect(controller.position.value, greaterThan(4));
      expect(
        controller.position.value,
        lessThanOrEqualTo(4 + HubPager.overscrollLimit),
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.position.value, 4.0);
      expect(changes, isEmpty);
    });
  });

  group('HubSwipeLock', () {
    testWidgets('在锁定区里按下的拖动不翻页；别处照常翻；手指抬起后登记清掉', (tester) async {
      await pumpPager(tester, lockTopOfFirst: true);
      await tester.dragFrom(const Offset(600, 100), const Offset(-700, 0));
      await tester.pumpAndSettle();
      expect(changes, isEmpty);
      expect(controller.position.value, 0.0);
      expect(controller.lockedPointers, isEmpty);

      await tester.dragFrom(const Offset(600, 700), const Offset(-700, 0));
      await tester.pumpAndSettle();
      expect(changes, [1]);
      expect(controller.position.value, 1.0);
    });

    testWidgets('没有翻页容器时什么也不做，只是原样显示里面的东西', (tester) async {
      await pumpDesign(tester, const HubSwipeLock(child: Text('画布')));
      expect(find.text('画布'), findsOneWidget);
    });

    testWidgets('取不到翻页状态时 maybeOf 是 null', (tester) async {
      late BuildContext captured;
      await pumpDesign(
        tester,
        Builder(
          builder: (context) {
            captured = context;
            return const SizedBox.shrink();
          },
        ),
      );
      expect(HubPagerScope.maybeOf(captured), isNull);
    });
  });

  group('路由从外面变了（点坞）', () {
    testWidgets('相邻页：滑过去，中途两页同时露出，不再通知', (tester) async {
      final host = await pumpPager(tester);
      host.jumpTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('页 0'), findsOneWidget);
      expect(find.text('页 1'), findsOneWidget);
      expect(find.text('页 2'), findsNothing);
      await tester.pumpAndSettle();
      expect(controller.position.value, 1.0);
      expect(find.text('页 0'), findsNothing);
      expect(changes, isEmpty, reason: '路由是外面改的，不用再通知');
    });

    testWidgets('隔着几页：只露出起点和终点两页，中间的页不闪过', (tester) async {
      final host = await pumpPager(tester);
      host.jumpTo(3);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('页 0'), findsOneWidget);
      expect(find.text('页 3'), findsOneWidget);
      for (final i in [1, 2, 4]) {
        expect(find.text('页 $i'), findsNothing, reason: '页 $i 不该露出来');
      }
      await tester.pumpAndSettle();
      expect(controller.position.value, 3.0);
      expect(find.text('页 3'), findsOneWidget);
      expect(find.text('页 0'), findsNothing);
    });

    testWidgets('中途手指按上去：动画停下，页面跟着手走', (tester) async {
      final host = await pumpPager(tester);
      host.jumpTo(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 60));
      final mid = controller.position.value;
      expect(mid, inExclusiveRange(0, 1));
      final gesture = await tester.startGesture(const Offset(600, 400));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-50, 0));
      await tester.pump();
      expect(controller.position.value, isNot(closeTo(mid, 0.001)));
      await gesture.up();
      await tester.pumpAndSettle();
    });
  });

  group('减少动态效果', () {
    testWidgets('点坞直接到位；手指拖的时候页面照样跟着走，松手也直接到位', (tester) async {
      disableAnimationsFor(tester);
      final host = await pumpPager(tester);
      host.jumpTo(3);
      await tester.pump();
      await tester.pump();
      expect(controller.position.value, 3.0);
      expect(find.text('页 3'), findsOneWidget);

      await tester.drag(find.byType(HubPager), const Offset(700, 0));
      await tester.pump();
      expect(controller.position.value, 2.0);
      expect(changes, [2]);
    });
  });
}
