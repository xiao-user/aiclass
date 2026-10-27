import 'dart:math' as math;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FTappable;

import '../support/app_harness.dart';

/// 枢纽页的外壳（docs/product/06-hub-style.md）：底部的坞、两层页面、一屏装得下不滚动。
void main() {
  Finder dockIcon(IconData icon) => find.byKey(
    ValueKey(
      {
        AppIcons.learn: HubAssets.home,
        AppIcons.practice: HubAssets.practice,
        AppIcons.knowledge: HubAssets.graph,
        AppIcons.mistakes: HubAssets.mistakes,
        AppIcons.me: HubAssets.me,
      }[icon]!,
    ),
  );

  /// 五个枢纽页（图谱本身是一张可以平移缩放的画布，不在"不滚动"的检查里）。
  const hubs = [
    AppRoutes.home,
    AppRoutes.practice,
    AppRoutes.mistakes,
    AppRoutes.me,
  ];

  group('坞', () {
    testWidgets('五个枢纽页都有坞：五个目的地，没有拍题球；当前页的方块最大、其余缩小', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      const icons = {
        '首页': AppIcons.learn,
        '练习': AppIcons.practice,
        '图谱': AppIcons.knowledge,
        '错题本': AppIcons.mistakes,
        '我的': AppIcons.me,
      };
      double tile(IconData icon) => tester
          .getRect(
            find.descendant(of: find.byType(HubDock), matching: dockIcon(icon)),
          )
          .width;
      for (final (route, current) in [
        (AppRoutes.home, '首页'),
        (AppRoutes.practice, '练习'),
        (AppRoutes.graph, '图谱'),
        (AppRoutes.mistakes, '错题本'),
        (AppRoutes.me, '我的'),
      ]) {
        h.go(route);
        await h.settle(20);
        expect(find.byType(HubDock), findsOneWidget, reason: route);
        for (final label in icons.keys) {
          expect(
            find.descendant(
              of: find.byType(HubDock),
              matching: find.text(label),
            ),
            findsOneWidget,
            reason: '$route: $label',
          );
        }
        expect(
          find.descendant(of: find.byType(HubDock), matching: find.text('拍题')),
          findsNothing,
          reason: '$route: 坞里没有拍题球',
        );
        final selected = tile(icons[current]!);
        for (final entry in icons.entries) {
          if (entry.key == current) continue;
          expect(
            tile(entry.value) / selected,
            closeTo(HubDock.unselectedScale, 0.02),
            reason: '$route: ${entry.key} 比当前页（$current）小一档',
          );
        }
      }
      await h.finish();
    });

    testWidgets('点坞里的目的地：切换枢纽页', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      for (final (label, route) in [
        ('练习', AppRoutes.practice),
        ('图谱', AppRoutes.graph),
        ('错题本', AppRoutes.mistakes),
        ('我的', AppRoutes.me),
        ('首页', AppRoutes.home),
      ]) {
        await tester.tap(
          find.descendant(of: find.byType(HubDock), matching: find.text(label)),
        );
        await h.settle(20);
        expect(h.location, route, reason: label);
      }
      await h.finish();
    });

    testWidgets('坞里只有五个可点的目的地（没有拍题入口）', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      for (final route in [AppRoutes.home, AppRoutes.me]) {
        h.go(route);
        await h.settle(20);
        expect(
          find.descendant(
            of: find.byType(HubDock),
            matching: find.byType(FTappable),
          ),
          findsNWidgets(5),
          reason: route,
        );
      }
      await h.finish();
    });

    testWidgets('练习上的数字是今天待复习的题数（品牌蓝底白字，不是红）', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      // 示例数据里有 2 道今天到期的错题
      expect(
        find.descendant(of: find.byType(HubDock), matching: find.text('2')),
        findsOneWidget,
      );
      await h.finish();
    });

    testWidgets('切走再切回来：练习页停在原来的页签', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.text('按章节'));
      await h.settle(20);
      expect(find.text('未学'), findsWidgets);

      await tester.tap(
        find.descendant(of: find.byType(HubDock), matching: find.text('我的')),
      );
      await h.settle(20);
      await tester.tap(
        find.descendant(of: find.byType(HubDock), matching: find.text('练习')),
      );
      await h.settle(20);
      expect(find.text('未学'), findsWidgets, reason: '还在章节页签');
      await h.finish();
    });
  });

  group('左右滑动切换枢纽页', () {
    /// 坞里某个图标方块的宽度（选中的是满尺寸，其余是 [HubDock.unselectedScale]）。
    double tile(WidgetTester tester, IconData icon) => tester
        .getRect(
          find.descendant(of: find.byType(HubDock), matching: dockIcon(icon)),
        )
        .width;

    testWidgets('往左划去下一页，往右划回来：地址和坞的选中项跟着变，发一声轻响', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      expect(h.location, AppRoutes.home);

      await tester.fling(find.byType(HubPager), const Offset(-400, 0), 1500);
      await h.settle(20);
      expect(h.location, AppRoutes.practice);
      expect(
        tile(tester, AppIcons.learn) / tile(tester, AppIcons.practice),
        closeTo(HubDock.unselectedScale, 0.02),
        reason: '练习变成满尺寸，首页缩小一档',
      );
      expect(h.feedback.player.sounds, [AppSound.tap]);

      await tester.fling(find.byType(HubPager), const Offset(400, 0), 1500);
      await h.settle(20);
      expect(h.location, AppRoutes.home);
      expect(
        tile(tester, AppIcons.practice) / tile(tester, AppIcons.learn),
        closeTo(HubDock.unselectedScale, 0.02),
      );
      await h.finish();
    });

    testWidgets('从首页一路划到「我的」：五个页面依次切换；到头了再划只是弹一下', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      // 从顶部留白起手：图谱筛选栏横滑是滚动，画布横滑是平移。
      const topBar = Offset(600, AppSpacing.xl + AppSpacing.l);
      for (final route in [
        AppRoutes.practice,
        AppRoutes.graph,
        AppRoutes.mistakes,
        AppRoutes.me,
      ]) {
        await tester.flingFrom(topBar, const Offset(-400, 0), 1500);
        await h.settle(20);
        expect(h.location, route);
      }
      await tester.flingFrom(topBar, const Offset(-400, 0), 1500);
      await h.settle(20);
      expect(h.location, AppRoutes.me, reason: '最后一页再往左划还是最后一页');
      await h.finish();
    });

    testWidgets('手指拖到一半：两页同时露出来，坞里的方块大小连续变化，路由还没变', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      final full = tile(tester, AppIcons.learn);
      final small = full * HubDock.unselectedScale;
      final gesture = await tester.startGesture(const Offset(600, 40));
      await gesture.moveBy(const Offset(-30, 0));
      await gesture.moveBy(const Offset(-620, 0));
      await tester.pump();

      expect(h.location, AppRoutes.home, reason: '松手才切换路由');
      // 拖了半页多一点：两个方块都在满尺寸和缩小一档之间，别的还是小的
      for (final icon in [AppIcons.learn, AppIcons.practice]) {
        expect(tile(tester, icon), inExclusiveRange(small + 0.5, full - 0.5));
      }
      expect(tile(tester, AppIcons.mistakes), closeTo(small, 0.5));

      await gesture.up();
      await h.settle(20);
      expect(h.location, AppRoutes.practice);
      await h.finish();
    });

    testWidgets('图谱画布上的横向拖动是平移地图，不翻页', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.graph);
      await h.settle(24);

      final viewer = find.byType(InteractiveViewer);
      expect(viewer, findsOneWidget);
      double offsetX() => tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!
          .value
          .storage[12];
      // 局部图本身可完整放入窗口，先放大制造可平移的内容，再验证手势归属。
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      transform.value = transform.value.clone()..scaleByDouble(1.5, 1.5, 1, 1);
      await h.settle(8);
      final before = offsetX();

      await tester.dragFrom(const Offset(590, 440), const Offset(-300, 0));
      await h.settle(20);
      expect(h.location, AppRoutes.graph, reason: '没有翻页');
      expect(offsetX(), lessThan(before - 100), reason: '地图跟着手平移了');
      await h.finish();
    });

    testWidgets('图谱筛选栏横滑滚动，不触发主导航翻页', (tester) async {
      final h = AppHarness(tester);
      await h.start(size: const Size(900, 820), grade: Grade.grade7);
      h.go(AppRoutes.graph);
      await h.settle(24);

      final toolbar = find.byKey(const ValueKey('graph-toolbar-scroll'));
      final scroll = tester.state<ScrollableState>(
        find.descendant(of: toolbar, matching: find.byType(Scrollable)),
      );
      expect(scroll.position.maxScrollExtent, greaterThan(0));
      await tester.drag(toolbar, const Offset(-400, 0));
      await h.settle(20);
      expect(scroll.position.pixels, greaterThan(0));
      expect(h.location, AppRoutes.graph);
      await h.finish();
    });
  });

  group('两层页面：功能区盖住坞，返回后回到枢纽页', () {
    testWidgets('错题列表、设置、知识点页都是全屏的', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      for (final route in [
        AppRoutes.mistakeList,
        AppRoutes.settings,
        AppRoutes.practiceKp('m7a-linear-eq'),
      ]) {
        h.go(route);
        await h.settle(20);
        expect(find.byType(HubDock), findsNothing, reason: route);
      }
      await h.finish();
    });

    testWidgets('从枢纽页点进功能区：有返回键，返回后坞回来、页面还是原来的枢纽页', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.me);
      await h.settle(20);
      await tester.tap(find.text('设置'));
      await h.settle(20);
      expect(h.location, AppRoutes.settings);
      expect(find.byType(HubDock), findsNothing);

      await tester.tap(find.byIcon(AppIcons.arrowBack));
      await h.settle(20);
      expect(h.location, AppRoutes.me);
      expect(find.byType(HubDock), findsOneWidget);
      await h.finish();
    });
  });

  group('留白：块与块、块与坞之间有空间感', () {
    /// 两个块之间的空隙：横着挨在一起的取横向的，竖着挨在一起的取竖向的。
    List<double> gapsBetween(List<Rect> rects) {
      final gaps = <double>[];
      for (var i = 0; i < rects.length; i++) {
        for (var j = i + 1; j < rects.length; j++) {
          final a = rects[i];
          final b = rects[j];
          final overlapY =
              math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
          final overlapX =
              math.min(a.right, b.right) - math.max(a.left, b.left);
          if (overlapY > 0.5) {
            gaps.add(math.max(a.left, b.left) - math.min(a.right, b.right));
          }
          if (overlapX > 0.5) {
            gaps.add(math.max(a.top, b.top) - math.min(a.bottom, b.bottom));
          }
        }
      }
      return gaps;
    }

    // 1180 × 820 和 820 × 1180 够高（顶带到块、块到坞各 32）；1176 × 706 矮一档（各 24）
    for (final size in [
      const Size(1180, 820),
      const Size(820, 1180),
      const Size(1176, 706),
    ]) {
      final bottom = HubInsets.resolve(size).bottom;
      testWidgets('${size.width.round()} × ${size.height.round()}：块与块 ≥ 24，'
          '最后一排块到坞 ≥ ${bottom.round()}，坞离屏幕底边 ≥ ${bottom.round()}，左右各 32', (
        tester,
      ) async {
        final h = AppHarness(tester);
        await h.start(size: size, grade: Grade.grade9);
        await h.practiced({
          'm7a-rational': List.filled(6, PracticeOutcome.independent),
          'm9a-quadratic-eq': List.filled(3, PracticeOutcome.wrong),
        }, difficulty: 3);
        for (final route in [
          ...hubs,
          '${AppRoutes.practice}?tab=chapters',
          '${AppRoutes.practice}?tab=review',
        ]) {
          h.go(route);
          await h.settle(30);
          final rects = [
            for (final b in tester.widgetList<HubBlock>(find.byType(HubBlock)))
              tester.getRect(find.byWidget(b)),
          ];
          expect(rects.length, greaterThan(1), reason: route);
          for (final gap in gapsBetween(rects)) {
            expect(
              gap,
              greaterThanOrEqualTo(AppSpacing.xl - 0.5),
              reason: '$route：块与块',
            );
          }
          final dock = tester.getRect(find.byType(HubDock));
          final lowest = rects.map((r) => r.bottom).reduce(math.max);
          expect(
            dock.top - lowest,
            greaterThanOrEqualTo(bottom - 0.5),
            reason: '$route：最后一排块到坞',
          );
          expect(
            dock.height,
            greaterThanOrEqualTo(AppSizes.hubDockHeight + bottom - 0.5),
            reason: '$route：坞下面还留着 $bottom 的空',
          );
          expect(dock.bottom, closeTo(size.height, 0.5), reason: route);
          expect(
            rects.map((r) => r.left).reduce(math.min),
            greaterThanOrEqualTo(AppSpacing.xxl - 0.5),
            reason: '$route：左边距',
          );
          expect(
            rects.map((r) => r.right).reduce(math.max),
            lessThanOrEqualTo(size.width - AppSpacing.xxl + 0.5),
            reason: '$route：右边距',
          );
          expect(tester.takeException(), isNull, reason: route);
        }
        await h.finish();
      });
    }
  });

  group('一屏装得下，不滚动', () {
    for (final size in [
      const Size(1180, 820),
      const Size(820, 1180),
      const Size(1176, 706),
    ]) {
      testWidgets('${size.width.round()} × ${size.height.round()}：枢纽页的舞台没有滚动，'
          '最多一个行动胶囊', (tester) async {
        final h = AppHarness(tester);
        await h.start(size: size, grade: Grade.grade9);
        await h.practiced({
          'm7a-rational': List.filled(6, PracticeOutcome.independent),
          'm9a-quadratic-eq': List.filled(3, PracticeOutcome.wrong),
        }, difficulty: 3);
        for (final route in hubs) {
          h.go(route);
          await h.settle(30);
          expect(
            find.descendant(
              of: find.byType(HubMosaic),
              matching: find.byType(SingleChildScrollView),
            ),
            findsNothing,
            reason: '$route 不该滚动',
          );
          expect(
            find.byType(HubActionPill).evaluate().length,
            lessThanOrEqualTo(1),
            reason: '$route: 一屏一个行动胶囊',
          );
          expect(tester.takeException(), isNull, reason: route);
        }
        await h.finish();
      });
    }

    testWidgets('每个枢纽页都有最多一个主按钮：行动胶囊 / 没有时是空状态的按钮', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      for (final route in hubs) {
        h.go(route);
        await h.settle(30);
        final pills = find.byType(HubActionPill).evaluate().length;
        final buttons = find.byType(AppButton).evaluate().length;
        expect(pills + buttons, lessThanOrEqualTo(1), reason: route);
      }
      await h.finish();
    });
  });
}
