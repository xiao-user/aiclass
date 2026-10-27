import 'dart:async';
import 'dart:math' as math;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/motion/book_geometry.dart';
import 'package:aiclass_pad/design_system/motion/book_motion.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  final books = [
    for (var i = 0; i < 5; i++)
      AppShelfBook(
        id: 'book$i',
        title: '科目$i',
        subtitle: '$i 道错题',
        color: AppBookColor.values[i],
      ),
  ];
  final opened = <int>[];
  Finder book(int i) => find.byKey(ValueKey('shelf-book-book$i'));
  SemanticsProperties navigation(WidgetTester tester) => tester
      .widget<Semantics>(find.byKey(const ValueKey('book-shelf-navigation')))
      .properties;
  void next(WidgetTester tester) => navigation(tester).onIncrease!();
  void previous(WidgetTester tester) => navigation(tester).onDecrease!();
  Future<void> start(
    WidgetTester tester, {
    Future<void> Function(int)? onOpen,
    Size size = const Size(1180, 820),
    List<AppShelfBook>? shelf,
    int initialIndex = 0,
    String? focusHint,
    FeedbackSink? sink,
  }) async {
    opened.clear();
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget content = AppBookShelf(
      books: shelf ?? books,
      initialIndex: initialIndex,
      focusHint: focusHint,
      onOpen:
          onOpen ??
          (i) async {
            opened.add(i);
          },
      positionLabel: (i, n) => '$i / $n',
    );
    if (sink != null) {
      content = AppFeedbackScope(sink: sink, child: content);
    }
    await tester.pumpWidget(designApp(content));
    await tester.pumpAndSettle();
  }

  testWidgets('没有重复标签或底部切换栏，键盘仍可切换', (tester) async {
    await start(tester);
    expect(find.byType(AppIconButton), findsNothing);
    expect(find.text('错题本'), findsNothing);
    expect(find.text('1 / 5'), findsNothing);
    Focus.of(
      tester.element(find.byKey(const ValueKey('book-shelf-navigation'))),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(navigation(tester).value, '2 / 5');
  });

  testWidgets('侧边第一次点击聚焦，再次点击进入，连点不重入且返回保留科目', (tester) async {
    final back = Completer<void>();
    await start(
      tester,
      onOpen: (i) {
        opened.add(i);
        return back.future;
      },
    );
    expect(tester.getCenter(book(0)).dx, closeTo(590, 1));
    expect(book(1).hitTestable(), findsOneWidget);
    await tester.tap(book(1));
    expect(opened, isEmpty);
    await tester.pump(const Duration(milliseconds: 40));
    await tester.tapAt(tester.getCenter(book(1)));
    expect(opened, isEmpty, reason: '聚焦过程中点击不能进入');
    await tester.pumpAndSettle();
    expect(tester.getCenter(book(1)).dx, closeTo(590, 1));
    await tester.tap(book(1));
    expect(opened, [1]);
    await tester.tap(book(1));
    expect(opened, [1]);
    back.complete();
    await tester.pumpAndSettle();
    expect(tester.getCenter(book(1)).dx, closeTo(590, 1));
  });

  // 聚焦后书一到位就能点进去：肉眼已经看到它停了，不必等 1.5 s 的回弹和尾段走完。
  // 每个时间点一个用例：书列的滚动位置、聚焦目标是有状态的，不能在一个用例里连着试。
  for (final elapsed in [150, 200, 300, 600, 900, 1300]) {
    testWidgets('聚焦 $elapsed ms 后点这本书就进入（回弹和尾段没有死窗口）', (tester) async {
      await start(tester);
      await tester.tap(book(1));
      await tester.pump();
      await tester.pump(Duration(milliseconds: elapsed));
      // 追着正在回弹的那本书点（它此刻不一定在正中）
      await tester.tapAt(tester.getCenter(book(1)));
      expect(opened, [1]);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('刚起飞（离中央还有半页多）点飞行中的这本书：先看它到位，不进入', (tester) async {
    await start(tester);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    await tester.tap(book(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      (pages.page! - 1).abs(),
      greaterThan(AppBookMetrics.enterReach),
      reason: '这个用例要在"还没到位"时点',
    );
    await tester.tapAt(tester.getCenter(book(1)));
    expect(opened, isEmpty);
    await tester.pumpAndSettle();
    expect(pages.page, closeTo(1, .001));
    expect(opened, isEmpty);
  });

  // 飞行途中点别处：不改目标、不打断聚焦，也不能让镜头往回走（"点一下又滑回去"）。
  for (final elapsed in [20, 40, 80, 150]) {
    testWidgets('聚焦 $elapsed ms 时点原来那一格：不回头、不进入，照常抵达', (tester) async {
      await start(tester);
      final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
      await tester.tap(book(1));
      await tester.pump();
      await tester.pump(Duration(milliseconds: elapsed));
      final before = pages.page!;
      // 书已经飞走，原来那一格落在别的书或空隙上
      await tester.tapAt(const Offset(590 + 264, 410));
      var lowest = pages.page!;
      for (var ms = 0; ms < 3500; ms += 16) {
        await tester.pump(const Duration(milliseconds: 16));
        if (pages.page! < lowest) lowest = pages.page!;
      }
      expect(
        before - lowest,
        lessThan(.02),
        reason: '页码不能往回走（回头 ${((before - lowest) * 264).round()} dp）',
      );
      expect(pages.page, closeTo(1, .001));
      expect(opened, isEmpty);
    });
  }

  testWidgets('聚焦途中点另一本侧书不改目标：它不会被追着滑走，也不会进入', (tester) async {
    await start(tester);
    await tester.tap(book(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(tester.getCenter(book(2)));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(navigation(tester).value, '2 / 5');
    expect(tester.getCenter(book(1)).dx, closeTo(590, 1));
  });

  testWidgets('拖动松手后吸附还在回弹，追着落点的那本书点一下就进入', (tester) async {
    await start(tester);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    // 慢甩半页：落点是第 2 本
    await tester.fling(find.byType(PageView), const Offset(-120, 0), 800);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(
      pages.position.isScrollingNotifier.value,
      isTrue,
      reason: '这个用例要在吸附途中点（此时 Scrollable 不让书自己接收触摸）',
    );
    await tester.tapAt(tester.getCenter(book(1)));
    expect(opened, [1]);
    await tester.pumpAndSettle();
  });

  testWidgets('点击聚焦遵循指定回弹，左右切换共用同一条曲线', (tester) async {
    await start(tester);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    pages.jumpToPage(1);
    await tester.pumpAndSettle();
    await tester.tap(book(2));
    await tester.pump();
    await tester.pump(
      Duration(
        microseconds: (AppBookMotion.duration.inMicroseconds * .197).round(),
      ),
    );
    expect(pages.page, closeTo(2.218, .003));
    expect(opened, isEmpty);
    await tester.pumpAndSettle();
    expect(pages.page, closeTo(2, .001));
    await tester.tap(book(1));
    await tester.pump();
    await tester.pump(
      Duration(
        microseconds: (AppBookMotion.duration.inMicroseconds * .197).round(),
      ),
    );
    expect(pages.page, closeTo(.782, .003));
    await tester.pumpAndSettle();
    expect(pages.page, closeTo(1, .001));
    expect(opened, isEmpty);
  });

  testWidgets('按压整本下沉不缩放，桌面位置不动，取消后复位', (tester) async {
    await start(tester);
    final before = tester.getRect(book(0));
    final volume = find.byKey(const ValueKey('shelf-volume-book0'));
    final ground = tester.getRect(volume);
    final gesture = await tester.startGesture(before.center);
    // 按下 100 ms 后才算"按住"（和滚动抢手势的判定时间），之后是一条弹簧：
    // 起步不是一下到位，中途会略冲过头再落回（snappy 约 6%）
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 40));
    expect(
      tester.getRect(book(0)).top - before.top,
      inExclusiveRange(.2, AppSpacing.xs * .6),
    );
    var deepest = 0.0;
    for (var ms = 0; ms < AppSprings.snappy.duration.inMilliseconds; ms += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      deepest = math.max(deepest, tester.getRect(book(0)).top - before.top);
    }
    expect(
      deepest,
      inExclusiveRange(AppSpacing.xs * 1.02, AppSpacing.xs * 1.12),
    );
    await tester.pump(AppSprings.snappy.duration);
    final pressed = tester.getRect(book(0));
    expect(pressed.width, closeTo(before.width, .01));
    expect(pressed.height, closeTo(before.height, .01));
    expect(pressed.top - before.top, closeTo(AppSpacing.xs, .02));
    expect(tester.getRect(volume), ground);
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(tester.getRect(book(0)), before);
    expect(opened, isEmpty);
  });

  testWidgets('减少动态效果时按压直接到位，没有弹簧过渡', (tester) async {
    await start(tester);
    disableAnimationsFor(tester);
    await tester.pumpAndSettle();
    final before = tester.getRect(book(0));
    final gesture = await tester.startGesture(before.center);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump();
    expect(
      tester.getRect(book(0)).top - before.top,
      closeTo(AppSpacing.xs, .001),
    );
    await gesture.cancel();
    await tester.pump();
    expect(tester.getRect(book(0)), before);
  });

  testWidgets('封面右侧圆角的透明区域不触发聚焦或进入', (tester) async {
    await start(tester);
    final rect = tester.getRect(book(0));
    await tester.tapAt(rect.topRight + const Offset(-1, 1));
    await tester.pumpAndSettle();
    await tester.tapAt(rect.bottomRight + const Offset(-1, -1));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.tap(book(0));
    await tester.pumpAndSettle();
    expect(opened, [0]);
  });

  testWidgets('点击聚焦途中可拖动接管，减少动态效果时仍先选中再进入', (tester) async {
    await start(tester);
    await tester.tap(book(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    await tester.fling(find.byType(PageView), const Offset(240, 0), 1100);
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(navigation(tester).value, '1 / 5');
    disableAnimationsFor(tester);
    await tester.pumpAndSettle();
    await tester.tap(book(1));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(navigation(tester).value, '2 / 5');
    await tester.tap(book(1));
    await tester.pumpAndSettle();
    expect(opened, [1]);
  });

  testWidgets('点击露出的封底侧面先聚焦，书与书之间的空隙不响应', (tester) async {
    await start(tester);
    final object = find.byKey(const ValueKey('shelf-volume-book1'));
    final size = tester.getSize(book(1));
    final geometry = AppBookGeometry(size: size, distance: 1);
    final origin = tester.getTopLeft(object);
    final side = geometry.project(
      0,
      size.height / 2,
      geometry.depth - geometry.skin / 2,
    );
    await tester.tapAt(origin + const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.tapAt(origin + side);
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(tester.getCenter(book(1)).dx, closeTo(590, 1));
    await tester.tap(book(1));
    expect(opened, [1]);
    await tester.pumpAndSettle();
  });

  testWidgets('中央完整大小，侧本收小，桌面投影稳定，拖动时连续选中', (tester) async {
    await start(tester);
    List<Offset> corners(int i) {
      final box = tester.renderObject<RenderBox>(book(i));
      return [
        box.localToGlobal(Offset.zero),
        box.localToGlobal(Offset(box.size.width, 0)),
        box.localToGlobal(Offset(0, box.size.height)),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      ];
    }

    final front = corners(0);
    final side = corners(1);
    double height(List<Offset> p) => p[2].dy - p[0].dy;
    expect((front[0].dy - front[1].dy).abs(), lessThan(height(front) * .02));
    expect((front[0].dx - front[2].dx).abs(), lessThan(height(front) * .04));
    // 轻透视保留自然比例，中央抬离桌面，侧边落回桌面。
    expect(side[0].dy, greaterThan(front[0].dy));
    expect(height(side) / height(front), inExclusiveRange(.74, .87));
    expect(side[1].dx - side[0].dx, lessThan(side[3].dx - side[2].dx));
    expect(front[3].dy, closeTo(front[2].dy, .01));
    expect(side[3].dy, closeTo(side[2].dy, .01));
    expect(side[2].dy - front[2].dy, closeTo(AppBookMetrics.lift, .01));
    final ground = tester.getBottomLeft(
      find.byKey(const ValueKey('shelf-volume-book0')),
    );
    expect(ground.dy, closeTo(side[2].dy, .01));

    final gesture = await tester.startGesture(tester.getCenter(book(0)));
    await gesture.moveBy(const Offset(-25, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-130, 0));
    await tester.pump(const Duration(milliseconds: 80));
    final incoming = corners(1);
    expect(height(incoming), greaterThan(height(side)));
    expect(height(incoming), lessThan(height(front)));
    expect(incoming[2].dy, inExclusiveRange(front[2].dy, side[2].dy));
    expect(incoming[3].dy, closeTo(incoming[2].dy, .01));
    await gesture.cancel();
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    disableAnimationsFor(tester);
    await tester.pumpAndSettle();
    final flat = corners(1);
    expect(flat[0].dy, closeTo(flat[1].dy, .01));
    expect(flat[0].dx, closeTo(flat[2].dx, .01));
    expect(
      height(flat),
      closeTo(
        tester.getSize(book(1)).height * AppBookMetrics.restingScale,
        .01,
      ),
    );
  });

  testWidgets('缩小后横屏中段五本均可点击，松手吸附按剩余距离回弹再落稳', (tester) async {
    await start(tester);
    final pages = tester.widget<PageView>(find.byType(PageView)).controller!;
    pages.jumpToPage(2);
    await tester.pumpAndSettle();
    for (var i = 0; i < 5; i++) {
      expect(book(i).hitTestable(), findsOneWidget);
    }
    pages.jumpToPage(0);
    await tester.pumpAndSettle();
    final slot = pages.position.viewportDimension * pages.viewportFraction;
    final gesture = await tester.startGesture(tester.getCenter(book(0)));
    await gesture.moveBy(const Offset(-25, 0));
    await tester.pump();
    await gesture.moveBy(Offset(-slot * .65, 0));
    await tester.pump(const Duration(milliseconds: 160));
    await gesture.up();
    var peak = 0.0;
    for (var i = 0; i < 45; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      if (pages.page! > peak) peak = pages.page!;
    }
    expect(peak, inExclusiveRange(1.05, 1.10));
    await tester.pumpAndSettle();
    expect(pages.page, closeTo(1, .001));
    expect(opened, isEmpty);
  });

  testWidgets('慢拖反向连续跟手，短拖回弹，不误触进入，取消手势可恢复', (tester) async {
    await start(tester);
    final center = tester.getCenter(book(0));
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(-25, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump(const Duration(milliseconds: 80));
    final left = tester.getCenter(book(0)).dx;
    expect(left, lessThan(center.dx));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getCenter(book(0)).dx, greaterThan(left));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(navigation(tester).value, '1 / 5');
    expect(opened, isEmpty);
    final cancel = await tester.startGesture(tester.getCenter(book(0)));
    await cancel.moveBy(const Offset(-25, 0));
    await tester.pump();
    await cancel.moveBy(const Offset(-35, 0));
    await tester.pump();
    await cancel.cancel();
    await tester.pumpAndSettle();
    expect(tester.getCenter(book(0)).dx, closeTo(590, 1));
    expect(opened, isEmpty);
  });

  testWidgets('快甩可切换，吸附未结束时反向接管，首尾不循环', (tester) async {
    await start(tester);
    await tester.fling(find.byType(PageView), const Offset(-260, 0), 1200);
    await tester.pump(const Duration(milliseconds: 30));
    final drag = await tester.startGesture(const Offset(600, 410));
    await drag.moveBy(const Offset(220, 0));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.up();
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    // 无可见导航条，读屏增减动作仍与手势共用控制器。
    for (var i = 0; i < 5 && navigation(tester).onIncrease != null; i++) {
      next(tester);
      await tester.pumpAndSettle();
    }
    expect(navigation(tester).value, '5 / 5');
    expect(navigation(tester).onIncrease, isNull);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1500);
    await tester.pumpAndSettle();
    expect(navigation(tester).value, '5 / 5');
    for (var i = 0; i < 5 && navigation(tester).onDecrease != null; i++) {
      previous(tester);
      await tester.pumpAndSettle();
    }
    expect(navigation(tester).value, '1 / 5');
  });

  testWidgets('进来就能用方向键（书列自带焦点），翻到新一本时响一次选中反馈', (tester) async {
    final events = _Events();
    await start(tester, sink: events);
    expect(events.fired, isEmpty, reason: '第一次显示不响');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(navigation(tester).value, '2 / 5');
    expect(events.fired, [FeedbackEvent.select]);
    // 慢拖过半页：中途换书响一次；拖回去没换书不响
    final gesture = await tester.startGesture(tester.getCenter(book(1)));
    await gesture.moveBy(const Offset(-25, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-200, 0));
    await tester.pump(const Duration(milliseconds: 80));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(navigation(tester).value, '3 / 5');
    expect(events.fired, [FeedbackEvent.select, FeedbackEvent.select]);
  });

  // 书列的滚动位置和选中的书是有状态的：每个起点一个用例，不在一个用例里换参数重来
  for (final (initial, label, centered) in [
    (3, '4 / 5', 3),
    (99, '5 / 5', 4),
    (-2, '1 / 5', 0),
  ]) {
    testWidgets('initialIndex $initial 决定第一次在中央的那本（越界夹在范围内）', (tester) async {
      await start(tester, initialIndex: initial);
      expect(navigation(tester).value, label);
      expect(tester.getCenter(book(centered)).dx, closeTo(590, 1));
    });
  }

  testWidgets('封面小字只在有内容时显示，读屏标签带上它，侧本带"先移到中间"的提示', (tester) async {
    final semantics = tester.ensureSemantics();
    final shelf = [
      for (var i = 0; i < 3; i++)
        AppShelfBook(
          id: 'book$i',
          title: '科目$i',
          subtitle: '$i 道错题',
          color: AppBookColor.values[i],
          note: i == 1 ? '2 道待复习' : null,
        ),
    ];
    await start(tester, shelf: shelf, focusHint: '再点一下进入');
    expect(find.text('2 道待复习'), findsOneWidget);
    expect(find.bySemanticsLabel('科目1，1 道错题，2 道待复习'), findsOneWidget);
    expect(find.bySemanticsLabel('科目0，0 道错题'), findsOneWidget);
    final side = tester.getSemantics(find.bySemanticsLabel('科目1，1 道错题，2 道待复习'));
    expect(side.hint, '再点一下进入');
    // 中央这一本不再提示
    final center = tester.getSemantics(find.bySemanticsLabel('科目0，0 道错题'));
    expect(center.hint, isEmpty);
    // 有小字的书和没有的书，题数的位置一致（小字占位但不画）
    final withNote =
        tester.getTopLeft(find.text('1 道错题')).dy -
        tester.getTopLeft(book(1)).dy;
    final without =
        tester.getTopLeft(find.text('2 道错题')).dy -
        tester.getTopLeft(book(2)).dy;
    expect(withNote, closeTo(without, .01));
    semantics.dispose();
  });

  testWidgets('窗口旋转保留科目，减少动态效果读屏直接切换，读屏有标题题数和选中状态', (tester) async {
    final semantics = tester.ensureSemantics();
    await start(tester);
    for (var i = 0; i < 2; i++) {
      next(tester);
      await tester.pumpAndSettle();
    }
    tester.view.physicalSize = const Size(820, 1180);
    await tester.pumpAndSettle();
    expect(navigation(tester).value, '3 / 5');
    expect(tester.getCenter(book(2)).dx, closeTo(410, 1));
    expect(find.bySemanticsLabel('科目2，2 道错题'), findsOneWidget);
    disableAnimationsFor(tester);
    await tester.pump();
    next(tester);
    await tester.pump();
    expect(navigation(tester).value, '4 / 5');
    expect(tester.getCenter(book(3)).dx, closeTo(410, 1));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    semantics.dispose();
  });
}

/// 记下页面触发过哪些反馈（不真的响）。
class _Events implements FeedbackSink {
  final fired = <FeedbackEvent>[];

  @override
  void fire(FeedbackEvent event) => fired.add(event);
}
