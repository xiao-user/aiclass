import 'dart:math' as math;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';

/// 枢纽页的外壳（docs/product/06-hub-style.md）：底部的坞、两层页面、一屏装得下不滚动。
void main() {
  /// 五个枢纽页（图谱本身是一张可以平移缩放的画布，不在"不滚动"的检查里）。
  const hubs = [
    AppRoutes.home,
    AppRoutes.practice,
    AppRoutes.mistakes,
    AppRoutes.me,
  ];

  group('坞', () {
    testWidgets('五个枢纽页都有坞：五个目的地 + 拍题球；当前页的小字加粗', (tester) async {
      final h = AppHarness(tester);
      await h.start();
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
        for (final label in ['首页', '练习', '图谱', '错题本', '我的', '拍题']) {
          expect(
            find.descendant(
              of: find.byType(HubDock),
              matching: find.text(label),
            ),
            findsOneWidget,
            reason: '$route: $label',
          );
        }
        final style = tester
            .widget<Text>(
              find.descendant(
                of: find.byType(HubDock),
                matching: find.text(current),
              ),
            )
            .style!;
        expect(style.fontWeight, FontWeight.w700, reason: '$route: $current');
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

    testWidgets('点拍题球：进入拍题（任何枢纽页都在）', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.me);
      await h.settle(20);
      await tester.tap(
        find.descendant(of: find.byType(HubDock), matching: find.text('拍题')),
      );
      await h.settle(20);
      expect(h.location, AppRoutes.capture);
      expect(find.byType(HubDock), findsNothing, reason: '拍题是全屏流程，盖住坞');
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

    for (final size in [const Size(1180, 820), const Size(820, 1180)]) {
      testWidgets('${size.width.round()} × ${size.height.round()}：块与块 ≥ 24，'
          '最后一排块到坞 ≥ 24，坞离屏幕底边 ≥ 24，左右各 32', (tester) async {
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
            greaterThanOrEqualTo(AppSpacing.xl - 0.5),
            reason: '$route：最后一排块到坞',
          );
          expect(
            dock.height,
            greaterThanOrEqualTo(AppSizes.hubDockHeight + AppSpacing.xl - 0.5),
            reason: '$route：坞下面还留着 24 的空',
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
    for (final size in [const Size(1180, 820), const Size(820, 1180)]) {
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
