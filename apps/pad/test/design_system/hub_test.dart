import 'dart:io';
import 'dart:math' as math;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FTappable;
import 'package:material_ui/material_ui.dart';

import 'design_harness.dart';

class RecordedFeedback implements FeedbackSink {
  final events = <FeedbackEvent>[];

  @override
  void fire(FeedbackEvent event) => events.add(event);
}

/// 一屏的窗口大小 + 字号，把 [child] 放进去（和真的 App 一样有设计系统外壳）。
Future<void> pumpHub(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1180, 820),
  TextScaler scaler = TextScaler.noScaling,
  RecordedFeedback? feedback,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    designApp(
      AppFeedbackScope(
        sink: feedback ?? RecordedFeedback(),
        child: HubScope(child: child),
      ),
      textScaler: scaler,
    ),
  );
  await settleHub(tester);
}

/// 入场动画走完：先让错开的 `Future.delayed` 到点，下一帧动画才开始，再推进到结束。
Future<void> settleHub(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 1500));
}

/// 点一下，再让 forui 的按压计时器（100 ms）走完，免得测试结束时还有没跑完的计时器。
Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Text 组件自己的样式（`textStyleOf` 读的是 DefaultTextStyle，看不到 Text 传的样式）。
TextStyle styleOf(WidgetTester tester, Finder text) =>
    tester.widget<Text>(text).style!;

SemanticsData semanticsOf(WidgetTester tester, Finder finder) =>
    tester.getSemantics(finder).getSemanticsData();

Widget _block(String title, {HubHue hue = HubHue.blue, VoidCallback? onTap}) =>
    HubBlock(hue: hue, title: title, subtitle: '$title的说明', onTap: onTap);

bool _overlap(Rect a, Rect b) {
  final i = a.intersect(b);
  return i.width > 0.5 && i.height > 0.5;
}

/// 块与块之间的空隙：横着挨在一起的（竖向有重叠）取横向的空隙，竖着挨在一起的取竖向的空隙。
List<double> _gapsBetween(List<Rect> rects) {
  final gaps = <double>[];
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      final a = rects[i];
      final b = rects[j];
      final overlapY = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
      final overlapX = math.min(a.right, b.right) - math.max(a.left, b.left);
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

void main() {
  group('马赛克的排法（layoutMosaic）', () {
    const area = Size(1000, 560);
    const gap = AppSpacing.xl;

    void expectInside(HubMosaicLayout layout, Size area) {
      final all = [?layout.hero, ...layout.cells];
      for (final r in all) {
        expect(r.left, greaterThanOrEqualTo(-0.01));
        expect(r.top, greaterThanOrEqualTo(-0.01));
        expect(r.right, lessThanOrEqualTo(area.width + 0.01));
        expect(r.bottom, lessThanOrEqualTo(layout.height + 0.01));
      }
      for (var i = 0; i < all.length; i++) {
        for (var j = i + 1; j < all.length; j++) {
          expect(_overlap(all[i], all[j]), isFalse, reason: '$i 和 $j 重叠');
        }
      }
    }

    test('横屏有主推块：主推块占 5/12 宽、通栏高；右边 5 块是 3 列两行，第一块占两格', () {
      final layout = layoutMosaic(
        area: area,
        window: WindowSizeClass.expanded,
        count: 5,
        hasHero: true,
      );
      expect(layout.scrolls, isFalse);
      expect(layout.height, area.height);
      expect(layout.hero!.width, closeTo((area.width - gap) * 5 / 12, 0.01));
      expect(layout.hero!.height, area.height);
      expect(layout.cells, hasLength(5));
      final unit = layout.cells[1].width; // 第二块是一格宽
      expect(layout.cells[0].width, closeTo(2 * unit + gap, 0.01));
      expect(layout.cells[0].top, layout.cells[1].top, reason: '第一行');
      expect(layout.cells[2].top, greaterThan(layout.cells[0].bottom));
      expect(layout.cells[2].width, closeTo(unit, 0.01));
      expectInside(layout, area);
    });

    test('横屏：4 块是 2 × 2；2 块上下叠；1 块占满；没有主推块时铺满舞台', () {
      final four = layoutMosaic(
        area: area,
        window: WindowSizeClass.large,
        count: 4,
        hasHero: true,
      );
      for (final r in four.cells) {
        expect(r.width, closeTo(four.cells.first.width, 0.01), reason: '四块一样宽');
      }
      expect(four.cells[0].top, four.cells[1].top);
      expect(four.cells[2].top, greaterThan(four.cells[0].bottom));

      final two = layoutMosaic(
        area: area,
        window: WindowSizeClass.large,
        count: 2,
        hasHero: true,
      );
      expect(two.cells[0].left, two.cells[1].left);
      expect(two.cells[1].top, greaterThan(two.cells[0].bottom));

      final one = layoutMosaic(
        area: area,
        window: WindowSizeClass.large,
        count: 1,
        hasHero: false,
      );
      expect(one.cells.single, Rect.fromLTWH(0, 0, area.width, area.height));

      final noHero = layoutMosaic(
        area: area,
        window: WindowSizeClass.large,
        count: 6,
        hasHero: false,
      );
      expect(noHero.hero, isNull);
      expect(
        noHero.cells.map((r) => r.right).reduce((a, b) => a > b ? a : b),
        closeTo(area.width, 0.01),
      );
      expectInside(noHero, area);
    });

    test('中央主任务组合：左右分组、奇数右上横卡；不同平板尺寸不重叠也不漏入口', () {
      for (final stage in [
        const Size(1116, 576),
        const Size(960, 544),
        const Size(936, 380),
      ]) {
        for (final count in [4, 5, 6]) {
          final layout = layoutMosaic(
            area: stage,
            window: WindowSizeClass.expanded,
            count: count,
            hasHero: true,
            arrangement: HubMosaicArrangement.centered,
          );
          expect(layout.cells, hasLength(count));
          expect(
            layout.scrolls,
            stage.height < AppSizes.hubBlockMinHeight * 2 + gap,
          );
          expect(
            layout.hero!.width,
            greaterThanOrEqualTo(AppSizes.hubHeroMinWidth),
          );
          for (final cell in layout.cells.take(2)) {
            expect(cell.right, lessThan(layout.hero!.left));
          }
          for (final cell in layout.cells.skip(2)) {
            expect(cell.left, greaterThan(layout.hero!.right));
          }
          for (final cell in layout.cells) {
            expect(cell.width, greaterThanOrEqualTo(AppSizes.hubCellMinWidth));
            expect(
              cell.height,
              greaterThanOrEqualTo(AppSizes.hubBlockMinHeight),
            );
          }
          if (count == 5) {
            expect(layout.cells[2].width, greaterThan(layout.cells[3].width));
          }
          expectInside(layout, Size(stage.width, layout.height));
        }
      }
      final narrow = layoutMosaic(
        area: const Size(700, 700),
        window: WindowSizeClass.expanded,
        count: 6,
        hasHero: true,
        arrangement: HubMosaicArrangement.centered,
      );
      expect(narrow.hero!.left, 0, reason: '三列放不下，退回两区');
      expectInside(narrow, const Size(700, 700));
    });

    test('竖屏（medium）：主推块在上面（约 1/3 高），下面是两列；奇数时第一块通栏', () {
      const portrait = Size(700, 900);
      final layout = layoutMosaic(
        area: portrait,
        window: WindowSizeClass.medium,
        count: 5,
        hasHero: true,
      );
      expect(layout.scrolls, isFalse);
      expect(layout.hero!.width, portrait.width);
      expect(
        layout.hero!.height,
        greaterThanOrEqualTo(AppSizes.hubHeroMinHeight),
      );
      expect(
        layout.hero!.height,
        lessThanOrEqualTo((portrait.height - gap) / 3),
      );
      for (final cell in layout.cells) {
        expect(cell.height, greaterThanOrEqualTo(AppSizes.hubBlockMinHeight));
      }
      expect(layout.cells[0].width, portrait.width, reason: '5 块：第一块通栏');
      expect(layout.cells[1].width, closeTo((portrait.width - gap) / 2, 0.01));
      expect(layout.cells[0].top, greaterThan(layout.hero!.bottom));
      expectInside(layout, portrait);
    });

    test('compact：单列从上到下，装得下时填满舞台', () {
      const phone = Size(360, 900);
      final layout = layoutMosaic(
        area: phone,
        window: WindowSizeClass.compact,
        count: 3,
        hasHero: true,
      );
      expect(layout.scrolls, isFalse);
      expect(layout.height, phone.height);
      final all = [layout.hero!, ...layout.cells];
      for (var i = 1; i < all.length; i++) {
        expect(all[i].top, greaterThanOrEqualTo(all[i - 1].bottom));
        expect(all[i].width, phone.width);
      }
      expect(all.last.bottom, closeTo(phone.height, 0.01));
    });

    test('装不下：scrolls 为真，每块保持最小高度，总高度变大（兜底）', () {
      const tiny = Size(360, 400);
      final layout = layoutMosaic(
        area: tiny,
        window: WindowSizeClass.compact,
        count: 4,
        hasHero: true,
      );
      expect(layout.scrolls, isTrue);
      expect(layout.height, greaterThan(tiny.height));
      for (final r in layout.cells) {
        expect(r.height, greaterThanOrEqualTo(AppSizes.hubBlockMinHeight));
      }
      expect(
        layout.hero!.height,
        greaterThanOrEqualTo(AppSizes.hubHeroMinHeight),
      );
    });

    test('横屏矮窗（高度不够两行）也走兜底，不会把块压扁', () {
      final layout = layoutMosaic(
        area: const Size(1000, 250),
        window: WindowSizeClass.expanded,
        count: 4,
        hasHero: false,
      );
      expect(layout.scrolls, isTrue);
      for (final r in layout.cells) {
        expect(r.height, greaterThanOrEqualTo(AppSizes.hubBlockMinHeight));
      }
    });

    test('右边的格子太窄就少放几列', () {
      final layout = layoutMosaic(
        area: const Size(700, 700),
        window: WindowSizeClass.expanded,
        count: 6,
        hasHero: true,
      );
      for (final r in layout.cells) {
        expect(r.width, greaterThanOrEqualTo(AppSizes.hubCellMinWidth - 0.01));
      }
      expectInside(layout, const Size(700, 700));
    });

    test('右边放不下一整排：主推块先让宽，保持两行三列（1024 × 768 的 iPad 不用滚动）', () {
      // 1024 宽 − 两边各 32；舞台高 = 768 − 顶带 72 − 上下边距 40 − 坞 88 − 底边 24
      const stage = Size(960, 544);
      final layout = layoutMosaic(
        area: stage,
        window: WindowSizeClass.expanded,
        count: 6,
        hasHero: true,
      );
      expect(layout.scrolls, isFalse, reason: '两行三列装得下');
      final preferred = (stage.width - gap) * 5 / 12;
      expect(layout.hero!.width, lessThan(preferred), reason: '主推块让出了宽度');
      expect(
        layout.hero!.width,
        greaterThanOrEqualTo(AppSizes.hubHeroMinWidth),
        reason: '但不会比最窄的还窄',
      );
      expect(
        layout.cells.map((r) => r.left).toSet(),
        hasLength(3),
        reason: '三列',
      );
      expect(
        layout.cells.map((r) => r.top).toSet(),
        hasLength(2),
        reason: '两行',
      );
      for (final r in layout.cells) {
        expect(r.width, greaterThanOrEqualTo(AppSizes.hubCellMinWidth - 0.01));
      }
      expectInside(layout, stage);
    });

    test('主推块让到最窄还放不下三列：少放一列、多放一行（不再让）', () {
      // 5/12 是 357；右边放三列要 552，最多只能让到 304 < 340：让到 340 为止，再少放一列
      const stage = Size(880, 700);
      final layout = layoutMosaic(
        area: stage,
        window: WindowSizeClass.expanded,
        count: 6,
        hasHero: true,
      );
      expect(layout.hero!.width, closeTo(AppSizes.hubHeroMinWidth, 0.01));
      expect(
        layout.cells.map((r) => r.left).toSet(),
        hasLength(2),
        reason: '两列',
      );
      expect(
        layout.cells.map((r) => r.top).toSet(),
        hasLength(3),
        reason: '三行',
      );
      for (final r in layout.cells) {
        expect(r.width, greaterThanOrEqualTo(AppSizes.hubCellMinWidth - 0.01));
      }
      expectInside(layout, stage);
    });

    test('有足够的宽度时主推块还是 5/12，不多让', () {
      final layout = layoutMosaic(
        area: const Size(1116, 596),
        window: WindowSizeClass.expanded,
        count: 6,
        hasHero: true,
      );
      expect(layout.hero!.width, closeTo((1116 - gap) * 5 / 12, 0.01));
      expect(layout.cells.map((r) => r.left).toSet(), hasLength(3));
    });

    test('没有任何块时不出错', () {
      final layout = layoutMosaic(
        area: area,
        window: WindowSizeClass.large,
        count: 0,
        hasHero: false,
      );
      expect(layout.cells, isEmpty);
      expect(layout.hero, isNull);
    });
  });

  group('等大的块网格（chooseGrid）', () {
    test('12 个章节：横屏 4 列 3 行；竖屏 3 列 4 行（每块的长宽比接近 1.3）', () {
      final landscape = chooseGrid(count: 12, area: const Size(1100, 560));
      expect((landscape.cols, landscape.rows), (4, 3));
      final portrait = chooseGrid(count: 12, area: const Size(760, 900));
      expect((portrait.cols, portrait.rows), (3, 4));
    });

    test('12 个章节装进各设备的舞台：都是 4 列 3 行，每块不矮于 144', () {
      // 舞台高 = 窗口高 − 顶带 72 − 坞和它下面 112 − 舞台上下边距 40；宽 = 窗口宽 − 左右 64
      for (final window in [
        const Size(1180, 820),
        const Size(1176, 706),
        const Size(1133, 744),
        const Size(1024, 768),
      ]) {
        final area = Size(window.width - 64, window.height - 72 - 112 - 40);
        final shape = chooseGrid(count: 12, area: area);
        expect((shape.cols, shape.rows), (4, 3), reason: '$window');
        final cellHeight = (area.height - AppSpacing.xl * 2) / 3;
        expect(
          cellHeight,
          greaterThanOrEqualTo(AppSizes.hubCellMinHeight),
          reason: '$window',
        );
      }
    });

    test('放不下就按宽度定列数、行数照需要', () {
      final shape = chooseGrid(count: 12, area: const Size(400, 200));
      expect(shape.cols, lessThanOrEqualTo(2));
      expect(shape.cols * shape.rows, greaterThanOrEqualTo(12));
    });

    test('最后一行不会是空的', () {
      for (var count = 1; count <= 14; count++) {
        final shape = chooseGrid(count: count, area: const Size(1100, 560));
        expect(
          (shape.rows - 1) * shape.cols,
          lessThan(count),
          reason: '$count',
        );
      }
    });

    test('0 个', () {
      expect(chooseGrid(count: 0, area: const Size(1100, 560)).cols, 0);
    });
  });

  group('留白（HubInsets）', () {
    // 宽度决定横向和块间隙的档，高度（是否 ≥ hubRoomyHeight）决定竖向的档
    const widths = [500.0, 700.0, 1000.0, 1400.0];
    const heights = [600.0, 700.0, 800.0, 1000.0];

    test('外边距 ≥ 块间隙 ≥ 块内边距（16）：每一档都是这样', () {
      for (final width in widths) {
        for (final height in heights) {
          final insets = HubInsets.resolve(Size(width, height));
          expect(
            insets.horizontal,
            greaterThanOrEqualTo(insets.gap),
            reason: '$width × $height',
          );
          expect(
            insets.gap,
            greaterThanOrEqualTo(AppSpacing.l),
            reason: '$width × $height',
          );
        }
      }
    });

    test('数值：窗口够高顶带到块、块到坞各 32；矮一点各收到 24；compact 各收一级', () {
      for (final width in [700.0, 1000.0, 1400.0]) {
        final roomy = HubInsets.resolve(Size(width, 800));
        expect(roomy.gap, AppSpacing.xl, reason: '$width');
        expect(roomy.horizontal, AppSpacing.xxl, reason: '$width');
        expect(roomy.top, AppSpacing.xxl, reason: '$width');
        expect(roomy.bottom, AppSpacing.xxl, reason: '$width');
        final short = HubInsets.resolve(Size(width, 706));
        expect(short.gap, AppSpacing.xl, reason: '$width');
        expect(short.horizontal, AppSpacing.xxl, reason: '$width');
        expect(short.top, AppSpacing.xl, reason: '$width');
        expect(short.bottom, AppSpacing.xl, reason: '$width');
      }
      final compactRoomy = HubInsets.resolve(const Size(500, 900));
      expect(compactRoomy.gap, AppSpacing.l);
      expect(compactRoomy.horizontal, AppSpacing.l);
      expect(compactRoomy.top, AppSpacing.l);
      expect(compactRoomy.bottom, AppSpacing.xl);
      final compactShort = HubInsets.resolve(const Size(500, 700));
      expect(compactShort.top, AppSpacing.m);
      expect(compactShort.bottom, AppSpacing.l);
    });

    test('竖向的档只看窗口高度是否 ≥ hubRoomyHeight（760）', () {
      const above = Size(1180, 760);
      const below = Size(1180, 759);
      expect(HubInsets.resolve(above).top, AppSpacing.xxl);
      expect(HubInsets.resolve(below).top, AppSpacing.xl);
    });

    test('舞台的四周边距由这四个值组成', () {
      for (final width in widths) {
        for (final height in heights) {
          final insets = HubInsets.resolve(Size(width, height));
          expect(
            insets.stage,
            EdgeInsets.fromLTRB(
              insets.horizontal,
              insets.top,
              insets.horizontal,
              insets.bottom,
            ),
          );
        }
      }
    });

    testWidgets('HubInsets.of 按窗口大小取档（和 resolve 一致）', (tester) async {
      late HubInsets seen;
      await pumpHub(
        tester,
        Builder(
          builder: (context) {
            seen = HubInsets.of(context);
            return const SizedBox.shrink();
          },
        ),
        size: const Size(1176, 706),
      );
      expect(seen.stage, HubInsets.resolve(const Size(1176, 706)).stage);
    });

    test('竖向让出的空间：1180 × 820 的舞台高 576，各设备装得下两行最小高度的块', () {
      // 舞台高 = 窗口高 − 顶带 72 − 舞台上下边距 − 坞 76 − 坞到底边（= 舞台下边距）
      double stageHeight(Size window) {
        final insets = HubInsets.resolve(window);
        return window.height -
            AppSizes.hubTopBarHeight -
            insets.top -
            2 * insets.bottom -
            AppSizes.hubDockHeight;
      }

      expect(stageHeight(const Size(1180, 820)), 576);
      expect(stageHeight(const Size(1176, 706)), 486);
      for (final window in const [
        Size(1180, 820),
        Size(1133, 744),
        Size(1176, 706),
        Size(1024, 768),
        Size(1280, 800),
      ]) {
        final twoRows =
            2 * AppSizes.hubBlockMinHeight + HubInsets.resolve(window).gap;
        expect(
          stageHeight(window),
          greaterThanOrEqualTo(twoRows),
          reason: '$window',
        );
      }
    });
  });

  group('HubMosaic', () {
    Widget stage(int blocks, {bool hero = true}) => HubMosaic(
      hero: hero ? _block('主推', hue: HubHue.indigo) : null,
      blocks: [for (var i = 0; i < blocks; i++) _block('块$i')],
    );

    testWidgets('横屏 1180 × 820：装得下，不出现滚动，块都在舞台里', (tester) async {
      await pumpHub(tester, stage(5));
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.byType(HubBlock), findsNWidgets(6));
      for (final block in tester.widgetList<HubBlock>(find.byType(HubBlock))) {
        final rect = tester.getRect(find.byWidget(block));
        expect(rect.bottom, lessThanOrEqualTo(820));
        expect(rect.right, lessThanOrEqualTo(1180));
      }
    });

    testWidgets('竖屏 820 × 1180：同样不滚动', (tester) async {
      await pumpHub(tester, stage(5), size: const Size(820, 1180));
      expect(find.byType(SingleChildScrollView), findsNothing);
    });

    for (final size in [
      const Size(1180, 820),
      const Size(820, 1180),
      const Size(1176, 706),
    ]) {
      final insets = HubInsets.resolve(size);
      testWidgets('留白 ${size.width.round()} × ${size.height.round()}：'
          '块与块 24、左右 32、顶带到块 ${insets.top.round()}、'
          '块到屏幕底边（坞的位置）${insets.bottom.round()}', (tester) async {
        await pumpHub(tester, stage(5), size: size);
        final rects = [
          for (final b in tester.widgetList<HubBlock>(find.byType(HubBlock)))
            tester.getRect(find.byWidget(b)),
        ];
        expect(rects, hasLength(6));
        final gaps = _gapsBetween(rects);
        expect(gaps, isNotEmpty);
        for (final g in gaps) {
          expect(g, greaterThanOrEqualTo(AppSpacing.xl - 0.01));
        }
        expect(gaps.reduce(math.min), closeTo(AppSpacing.xl, 0.01));
        expect(
          rects.map((r) => r.left).reduce(math.min),
          closeTo(AppSpacing.xxl, 0.01),
        );
        expect(
          rects.map((r) => r.right).reduce(math.max),
          closeTo(size.width - AppSpacing.xxl, 0.01),
        );
        expect(
          rects.map((r) => r.top).reduce(math.min),
          closeTo(insets.top, 0.01),
        );
        expect(
          rects.map((r) => r.bottom).reduce(math.max),
          closeTo(size.height - insets.bottom, 0.01),
        );
      });
    }

    for (final (size, top, bottom) in [
      (const Size(420, 860), AppSpacing.l, AppSpacing.xl),
      (const Size(420, 700), AppSpacing.m, AppSpacing.l),
    ]) {
      testWidgets('compact 的留白各收一级（${size.height.round()} 高）：'
          '间隙 16、左右 16、上 ${top.round()}、下 ${bottom.round()}', (tester) async {
        await pumpHub(tester, stage(2, hero: false), size: size);
        expect(find.byType(SingleChildScrollView), findsNothing);
        final rects = [
          for (final b in tester.widgetList<HubBlock>(find.byType(HubBlock)))
            tester.getRect(find.byWidget(b)),
        ];
        expect(_gapsBetween(rects).single, closeTo(AppSpacing.l, 0.01));
        expect(rects.first.left, closeTo(AppSpacing.l, 0.01));
        expect(rects.first.right, closeTo(size.width - AppSpacing.l, 0.01));
        expect(rects.first.top, closeTo(top, 0.01));
        expect(rects.last.bottom, closeTo(size.height - bottom, 0.01));
      });
    }

    testWidgets('窄窗 + "特大"字号放不下：才出现滚动，而且不溢出', (tester) async {
      await pumpHub(
        tester,
        stage(5),
        size: const Size(420, 700),
        scaler: const TextScaler.linear(1.3),
      );
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1000 × 600 的安卓横屏 × "特大"字号：不溢出', (tester) async {
      await pumpHub(
        tester,
        stage(5),
        size: const Size(1000, 600),
        scaler: const TextScaler.linear(1.3),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('入场：错开升起，最后都在原位', (tester) async {
      tester.view
        ..physicalSize = const Size(1180, 820)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(designApp(HubScope(child: stage(3))));
      await tester.pump(const Duration(milliseconds: 1));
      final first = find.text('主推');
      final last = find.text('块2');
      final firstBefore = tester.getTopLeft(first).dy;
      final lastBefore = tester.getTopLeft(last).dy;
      await settleHub(tester);
      final firstAfter = tester.getTopLeft(first).dy;
      final lastAfter = tester.getTopLeft(last).dy;
      expect(firstAfter, lessThan(firstBefore), reason: '升起');
      expect(lastAfter, lessThan(lastBefore), reason: '升起');
      expect(
        firstBefore - firstAfter,
        closeTo(lastBefore - lastAfter, 0.5),
        reason: '都从下面 12 dp 升起',
      );
    });
  });

  group('HubGrid', () {
    testWidgets('12 个块：横屏装得下不滚动', (tester) async {
      await pumpHub(
        tester,
        HubGrid(children: [for (var i = 0; i < 12; i++) _block('章$i')]),
      );
      expect(find.byType(SingleChildScrollView), findsNothing);
      expect(find.byType(HubBlock), findsNWidgets(12));
    });

    testWidgets('12 个块：块与块的间隙是 24，一行一行对齐', (tester) async {
      await pumpHub(
        tester,
        HubGrid(children: [for (var i = 0; i < 12; i++) _block('章$i')]),
      );
      final rects = [
        for (final b in tester.widgetList<HubBlock>(find.byType(HubBlock)))
          tester.getRect(find.byWidget(b)),
      ];
      final gaps = _gapsBetween(rects);
      expect(gaps.reduce(math.min), closeTo(AppSpacing.xl, 0.01));
      expect(
        rects.map((r) => r.bottom).reduce(math.max),
        closeTo(820 - HubInsets.resolve(const Size(1180, 820)).bottom, 0.01),
        reason: '最后一排到窗口底边（坞的位置）是 HubInsets.bottom（32）',
      );
    });

    testWidgets('没有块时什么都不画', (tester) async {
      await pumpHub(tester, const HubGrid(children: []));
      expect(find.byType(HubBlock), findsNothing);
    });
  });

  group('HubBlock', () {
    testWidgets('点整块触发回调；读屏读"标题，说明"并且是按钮', (tester) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await pumpHub(
        tester,
        Center(
          child: SizedBox(
            width: 300,
            height: 180,
            child: _block('拍题', onTap: () => taps++),
          ),
        ),
      );
      final data = semanticsOf(tester, find.byType(HubBlock));
      expect(data.label, '拍题，拍题的说明');
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hasAction(SemanticsAction.tap), isTrue);
      expect(
        find.bySemanticsLabel('拍题'),
        findsNothing,
        reason: '标题和说明已经在块的标签里，不再单独读一遍',
      );
      await tapAndWait(tester, find.byType(HubBlock));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('没传 onTap 时只是展示，点不动', (tester) async {
      await pumpHub(
        tester,
        Center(child: SizedBox(width: 300, height: 180, child: _block('展示'))),
      );
      await tester.tap(find.byType(HubBlock));
      expect(tester.takeException(), isNull);
    });

    testWidgets('普通色块纯色，白字、圆角28，无渐变、描边和外部光晕', (tester) async {
      await pumpHub(
        tester,
        Center(
          child: SizedBox(
            width: 300,
            height: 180,
            child: _block('块', hue: HubHue.coral),
          ),
        ),
      );
      final fills = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(HubBlock),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((d) => d.decoration)
          .whereType<ShapeDecoration>();
      expect(fills.single.color, HubHue.coral.fill);
      expect(fills.every((d) => d.gradient == null), isTrue);
      expect(styleOf(tester, find.text('块')).color, HubPalette.onHub);
      expect(
        tester
            .widget<ClipRSuperellipse>(
              find.descendant(
                of: find.byType(HubBlock),
                matching: find.byType(ClipRSuperellipse),
              ),
            )
            .borderRadius,
        AppRadii.hubBlock,
      );
      // 颜色只负责主次层级，不再按入口画独立彩色块。
      final glow = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(HubBlock),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((d) => d.decoration)
          .whereType<ShapeDecoration>()
          .first;
      expect(glow.shape, isA<RoundedSuperellipseBorder>());
      expect((glow.shape as RoundedSuperellipseBorder).side, BorderSide.none);
      expect(glow.gradient, isNull);
      expect(glow.shadows, anyOf(isNull, isEmpty));
    });

    testWidgets('块够宽才放真实插图，窄了就不放', (tester) async {
      Widget withArt(double width) => Center(
        child: SizedBox(
          width: width,
          height: 200,
          child: const HubBlock(
            hue: HubHue.cyan,
            title: '练习册',
            subtitle: '说明',
            art: SizedBox(key: ValueKey('real-art')),
          ),
        ),
      );
      await pumpHub(tester, withArt(420));
      expect(find.byKey(const ValueKey('real-art')), findsOneWidget);
      await pumpHub(tester, withArt(220));
      expect(find.byKey(const ValueKey('real-art')), findsNothing);
    });

    testWidgets('最矮的块（最小高度）里，图标 + 标题 + 说明 + 胶囊也放得下', (tester) async {
      await pumpHub(
        tester,
        const Center(
          child: SizedBox(
            width: 220,
            height: AppSizes.hubBlockMinHeight,
            child: HubBlock(
              hue: HubHue.cyan,
              icon: AppIcons.knowledge,
              title: '标题',
              subtitle: '一句很长很长很长很长很长很长很长很长很长很长的说明',
              footer: HubPill(label: '胶囊'),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('图标徽章和标题在同一行', (tester) async {
      await pumpHub(
        tester,
        const Center(
          child: SizedBox(
            width: 300,
            height: 180,
            child: HubBlock(
              hue: HubHue.violet,
              icon: AppIcons.knowledge,
              title: '知识图谱',
            ),
          ),
        ),
      );
      expect(
        tester.getCenter(find.byIcon(AppIcons.filled(AppIcons.knowledge))).dy,
        closeTo(tester.getCenter(find.text('知识图谱')).dy, 2),
      );
    });

    testWidgets('builder 拿到块里面可用的大小（扣掉内边距）', (tester) async {
      BoxConstraints? seen;
      await pumpHub(
        tester,
        Center(
          child: SizedBox(
            width: 400,
            height: 300,
            child: HubBlock(
              hue: HubHue.blue,
              builder: (context, inner) {
                seen = inner;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(seen!.maxWidth, 400 - 2 * AppSpacing.l);
      expect(seen!.maxHeight, 300 - 2 * AppSpacing.l);
    });

    testWidgets('主推块的内边距更大', (tester) async {
      BoxConstraints? seen;
      await pumpHub(
        tester,
        Center(
          child: SizedBox(
            width: 400,
            height: 300,
            child: HubBlock(
              hue: HubHue.blue,
              featured: true,
              builder: (context, inner) {
                seen = inner;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(seen!.maxWidth, 400 - 2 * AppSpacing.xl);
    });
  });

  group('胶囊', () {
    testWidgets('信息胶囊：高 32，点不动；传了 onTap 就是按钮，触控 ≥ 48', (tester) async {
      await pumpHub(
        tester,
        const Column(
          children: [HubPill(label: '只看看', icon: AppIcons.timer)],
        ),
      );
      expect(
        tester.getSize(find.byType(HubPill)).height,
        AppSizes.hubPillHeight,
      );

      var taps = 0;
      await pumpHub(
        tester,
        Column(
          children: [HubPill(label: '手写提问', onTap: () => taps++)],
        ),
      );
      expect(
        tester.getSize(find.byType(HubPill)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      await tapAndWait(tester, find.text('手写提问'));
      expect(taps, 1);
    });

    testWidgets('行动胶囊：渐变 + 深色字，点一下有 press 的反馈；高 ≥ 48', (tester) async {
      final recorder = RecordedFeedback();
      var pressed = 0;
      await pumpHub(
        tester,
        Column(
          children: [HubActionPill(label: '开始', onPressed: () => pressed++)],
        ),
        feedback: recorder,
      );
      expect(
        tester.getSize(find.byType(HubActionPill)).height,
        greaterThanOrEqualTo(AppSizes.hubActionHeight),
      );
      expect(styleOf(tester, find.text('开始')).color, HubPalette.onAction);
      await tapAndWait(tester, find.text('开始'));
      expect(pressed, 1);
      expect(recorder.events, [FeedbackEvent.press]);
    });

    testWidgets('行动胶囊没传 onPressed：只是示意，点它不发声', (tester) async {
      final recorder = RecordedFeedback();
      await pumpHub(
        tester,
        const Column(children: [HubActionPill(label: '开始')]),
        feedback: recorder,
      );
      await tapAndWait(tester, find.text('开始'));
      expect(recorder.events, isEmpty);
    });

    testWidgets('玻璃胶囊（放在背景上）和深色玻璃胶囊底色不同', (tester) async {
      await pumpHub(
        tester,
        const Column(
          children: [
            HubPill(label: '深色'),
            HubPill(label: '玻璃', glass: true),
          ],
        ),
      );
      Color? fillOf(String label) => fillColorOf(
        tester,
        find.ancestor(of: find.text(label), matching: find.byType(HubPill)),
      );
      expect(fillOf('深色'), HubPalette.chipFill);
      expect(fillOf('玻璃'), HubPalette.glassFill);
    });
  });

  group('HubTopBar / HubTabs', () {
    testWidgets('标题、头像、右边的胶囊；高 72', (tester) async {
      await pumpHub(
        tester,
        const Align(
          alignment: Alignment.topCenter,
          child: HubTopBar(
            leading: AppAvatar(initial: '明'),
            title: '晚上好，小明',
            trailing: [HubPill(label: '今天学了 12 分钟', glass: true)],
          ),
        ),
      );
      expect(find.text('晚上好，小明'), findsOneWidget);
      expect(find.text('今天学了 12 分钟'), findsOneWidget);
      expect(
        tester.getSize(find.byType(HubTopBar)).height,
        AppSizes.hubTopBarHeight,
      );
    });

    testWidgets('页签：当前页加粗，切换有 tab 反馈；点当前页没有回调', (tester) async {
      final recorder = RecordedFeedback();
      String selected = 'a';
      await pumpHub(
        tester,
        StatefulBuilder(
          builder: (context, setState) => HubTopBar(
            tabs: HubTabs<String>(
              selected: selected,
              onChanged: (v) => setState(() => selected = v),
              tabs: const [
                HubTab(value: 'a', label: '推荐'),
                HubTab(value: 'b', label: '章节'),
                HubTab(value: 'c', label: '错题复习 3'),
              ],
            ),
          ),
        ),
        feedback: recorder,
      );
      expect(styleOf(tester, find.text('推荐')).fontWeight, FontWeight.w700);
      expect(styleOf(tester, find.text('章节')).fontWeight, FontWeight.w500);

      await tapAndWait(tester, find.text('推荐'));
      expect(recorder.events, isEmpty, reason: '点当前页什么都不发生');
      await tapAndWait(tester, find.text('错题复习 3'));
      expect(selected, 'c');
      expect(recorder.events, [FeedbackEvent.tab]);
      expect(styleOf(tester, find.text('错题复习 3')).fontWeight, FontWeight.w700);
    });

    testWidgets('页签触控高度 ≥ 48；读屏标签是页签名并标出选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHub(
        tester,
        HubTopBar(
          tabs: HubTabs<int>(
            selected: 1,
            onChanged: (_) {},
            tabs: const [
              HubTab(value: 1, label: '推荐'),
              HubTab(value: 2, label: '章节'),
            ],
          ),
        ),
      );
      for (final label in ['推荐', '章节']) {
        final tapRegion = find.ancestor(
          of: find.text(label),
          matching: find.byType(FTappable),
        );
        expect(
          tester.getSize(tapRegion).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
        );
      }
      final selected = semanticsOf(tester, find.bySemanticsLabel('推荐'));
      expect(selected.flagsCollection.isButton, isTrue);
      expect(selected.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(selected.hasAction(SemanticsAction.tap), isTrue);
      expect(
        semanticsOf(
          tester,
          find.bySemanticsLabel('章节'),
        ).flagsCollection.isSelected.toBoolOrNull(),
        isFalse,
      );
      handle.dispose();
    });
  });

  group('HubDock', () {
    const destinations = [
      HubDestination(icon: AppIcons.learn, label: '学习', hue: HubHue.indigo),
      HubDestination(
        icon: AppIcons.practice,
        label: '练习',
        hue: HubHue.blue,
        badgeCount: 6,
      ),
      HubDestination(icon: AppIcons.knowledge, label: '图谱', hue: HubHue.violet),
      HubDestination(icon: AppIcons.mistakes, label: '错题本', hue: HubHue.coral),
      HubDestination(icon: AppIcons.me, label: '我的', hue: HubHue.cyan),
    ];

    Widget dock({
      int selected = 0,
      ValueChanged<int>? onSelected,
      ValueNotifier<double>? position,
    }) => Align(
      alignment: Alignment.bottomCenter,
      child: HubDock(
        destinations: destinations,
        selectedIndex: selected,
        onSelected: onSelected ?? (_) {},
        position: position,
      ),
    );

    /// 第 [i] 个方块（图标）实际画出来的大小：缩放之后的。
    double tileExtent(WidgetTester tester, IconData icon) =>
        tester.getRect(find.byIcon(icon)).width;

    testWidgets('五个目的地；没有外层的长条（没有背景模糊）；宽窗里不超过最大宽度', (tester) async {
      await pumpHub(tester, dock());
      for (final label in ['学习', '练习', '图谱', '错题本', '我的']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.byType(BackdropFilter), findsNothing);
      final size = tester.getSize(find.byType(HubDock));
      expect(size.width, lessThanOrEqualTo(1180));
      expect(size.height, greaterThanOrEqualTo(AppSizes.hubDockHeight));
      final first = tester.getRect(find.text('学习'));
      final last = tester.getRect(find.text('我的'));
      expect(
        last.right - first.left,
        lessThanOrEqualTo(AppSizes.hubDockMaxWidth),
      );
    });

    testWidgets('没有拍题球；点一项：回调带序号、有 tab 反馈', (tester) async {
      final recorder = RecordedFeedback();
      int? picked;
      await pumpHub(
        tester,
        dock(onSelected: (i) => picked = i),
        feedback: recorder,
      );
      expect(find.text('拍题'), findsNothing);
      await tapAndWait(tester, find.text('错题本'));
      expect(picked, 3);
      expect(recorder.events, [FeedbackEvent.tab]);
    });

    testWidgets('选中和没选中只差大小：小字的颜色和字重都不变；数字角标是白底蓝字', (tester) async {
      await pumpHub(tester, dock(selected: 2));
      for (final label in ['图谱', '学习']) {
        final style = styleOf(tester, find.text(label));
        expect(style.fontWeight, isNot(FontWeight.w700), reason: label);
        expect(style.color, HubPalette.onHubMuted, reason: label);
      }
      expect(find.text('6'), findsOneWidget);
      expect(styleOf(tester, find.text('6')).color, HubPalette.blockAccent);
      expect(find.text('0'), findsNothing);
    });

    testWidgets('选中的方块满尺寸，其余缩到 86%（没有光圈、发光和描边）', (tester) async {
      await pumpHub(tester, dock(selected: 2));
      final selected = tileExtent(tester, AppIcons.knowledge);
      final other = tileExtent(tester, AppIcons.learn);
      expect(other / selected, closeTo(HubDock.unselectedScale, 0.01));
      // 方块自己：渐变超椭圆，没有描边、没有阴影
      final tile =
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: find.byIcon(AppIcons.knowledge),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      expect(tile.shape, isA<RoundedSuperellipseBorder>());
      expect((tile.shape as RoundedSuperellipseBorder).side, BorderSide.none);
      expect(tile.shadows, anyOf(isNull, isEmpty));
    });

    testWidgets('方块的大小跟着翻页位置连续变化：1.5 时第二、第三个一样大', (tester) async {
      final position = ValueNotifier<double>(1);
      addTearDown(position.dispose);
      await pumpHub(tester, dock(selected: 1, position: position));
      final full = tileExtent(tester, AppIcons.practice);
      expect(
        tileExtent(tester, AppIcons.knowledge) / full,
        closeTo(0.86, 0.01),
      );
      position.value = 1.5;
      await tester.pump();
      const half = (1 + HubDock.unselectedScale) / 2;
      expect(tileExtent(tester, AppIcons.practice) / full, closeTo(half, 0.01));
      expect(
        tileExtent(tester, AppIcons.knowledge) / full,
        closeTo(half, 0.01),
      );
      position.value = 2;
      await tester.pump();
      expect(tileExtent(tester, AppIcons.knowledge), closeTo(full, 0.01));
    });

    testWidgets('读屏：每项读名字并报告选中；触控 ≥ 48', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHub(tester, dock(selected: 1));
      final practice = semanticsOf(tester, find.bySemanticsLabel('练习'));
      expect(practice.flagsCollection.isButton, isTrue);
      expect(practice.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      expect(practice.hasAction(SemanticsAction.tap), isTrue);
      expect(
        semanticsOf(
          tester,
          find.bySemanticsLabel('学习'),
        ).flagsCollection.isSelected.toBoolOrNull(),
        isFalse,
      );
      for (final label in ['学习', '我的']) {
        final tappable = find.ancestor(
          of: find.text(label),
          matching: find.byType(FTappable),
        );
        expect(
          tester.getSize(tappable).height,
          greaterThanOrEqualTo(AppSizes.minTouchTarget),
          reason: label,
        );
      }
      handle.dispose();
    });

    testWidgets('compact：方块缩小，小字还在', (tester) async {
      await pumpHub(tester, dock());
      final regular = tileExtent(tester, AppIcons.learn);
      await pumpHub(tester, dock(), size: const Size(400, 800));
      expect(find.text('学习'), findsOneWidget);
      expect(tileExtent(tester, AppIcons.learn), lessThan(regular));
    });

    testWidgets('"特大"字号不溢出，坞随字号长高', (tester) async {
      await pumpHub(tester, dock());
      final normal = tester.getSize(find.byType(HubDock)).height;
      await pumpHub(tester, dock(), scaler: const TextScaler.linear(1.3));
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(HubDock)).height,
        greaterThanOrEqualTo(normal),
      );
    });
  });

  group('AssetSlot / ArtSlots', () {
    testWidgets('卡片原图背景保持内容尺寸、沿父级圆角裁切且不阻挡操作', (tester) async {
      var taps = 0;
      Future<void> show({ArtSlot? background}) => pumpHub(
        tester,
        Center(
          child: SizedBox(
            width: 360,
            height: 240,
            child: HubBlock(
              hue: HubHue.blue,
              backgroundArt: background,
              title: '拍照答题',
              onTap: () => taps++,
            ),
          ),
        ),
      );
      await show();
      final titleRect = tester.getRect(find.text('拍照答题'));
      await show(background: ArtSlots.homeCapture);
      expect(tester.getRect(find.text('拍照答题')), titleRect);
      expect(
        find.ancestor(
          of: find.byType(HubArtBackdrop),
          matching: find.byType(ClipRSuperellipse),
        ),
        findsOneWidget,
      );
      final backdrop = find.byType(HubArtBackdrop);
      final ignore = tester.widget<IgnorePointer>(
        find.descendant(of: backdrop, matching: find.byType(IgnorePointer)),
      );
      expect(ignore.ignoring, isTrue);
      await tester.tap(find.text('拍照答题'));
      await settleHub(tester);
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('素材没到位：不显示框、图标或素材名，读屏跳过', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHub(
        tester,
        const Center(
          child: SizedBox(
            width: 240,
            height: 180,
            child: AssetSlot(ArtSlots.homeNextStep),
          ),
        ),
      );
      expect(find.text('home/next-step'), findsNothing);
      expect(find.bySemanticsLabel('home/next-step'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AssetSlot),
          matching: find.byType(DecoratedBox),
        ),
        findsNothing,
      );
      expect(find.byIcon(AppIcons.artPlaceholder), findsNothing);
      expect(
        AssetSlot.available(const AssetSlot(ArtSlots.homeNextStep)),
        isFalse,
      );
      handle.dispose();
    });

    testWidgets('小尺寸也不显示占位图标', (tester) async {
      await pumpHub(
        tester,
        const Center(
          child: SizedBox(
            width: 48,
            height: 48,
            child: AssetSlot(ArtSlots.homeTry),
          ),
        ),
      );
      expect(find.text('home/try'), findsNothing);
      expect(find.byIcon(AppIcons.artPlaceholder), findsNothing);
    });

    test('每个插图位的名字不重复、大小有效、路径在 assets/art/ 下', () {
      final names = [for (final slot in ArtSlots.all) slot.name];
      expect(names.toSet().length, names.length);
      for (final slot in ArtSlots.all) {
        expect(slot.width, greaterThan(0));
        expect(slot.height, greaterThan(0));
        expect(slot.description, isNotEmpty);
        expect(slot.assetPath, 'assets/art/${slot.name}.png');
      }
    });

    test('清单和文档 06 第 7 节的表一致：每一项都登记在文档里', () {
      final doc = File('../../docs/product/06-hub-style.md').readAsStringSync();
      for (final slot in ArtSlots.all) {
        expect(
          doc,
          contains('`${slot.name}`'),
          reason: '${slot.name} 没有写进 docs/product/06-hub-style.md 第 7 节',
        );
      }
    });

    test('标成 ready 的素材文件真的存在；assets/art/ 里的 PNG 都登记过', () {
      for (final slot in ArtSlots.all.where((s) => s.ready)) {
        expect(File(slot.assetPath).existsSync(), isTrue, reason: slot.name);
      }
      final dir = Directory('assets/art');
      expect(dir.existsSync(), isTrue, reason: 'pubspec 里声明了 assets/art/');
      final registered = {for (final s in ArtSlots.all) s.assetPath};
      for (final file in dir.listSync(recursive: true).whereType<File>()) {
        final path = file.path.replaceAll(r'\', '/');
        if (!path.endsWith('.png')) continue;
        expect(registered, contains(path), reason: '$path 没有在 ArtSlots 里登记');
      }
    });
  });

  group('HubScope', () {
    testWidgets('整棵子树是深色主题，状态栏用浅色图标', (tester) async {
      Brightness? seen;
      await pumpHub(
        tester,
        Builder(
          builder: (context) {
            seen = Theme.of(context).brightness;
            return const SizedBox.shrink();
          },
        ),
      );
      expect(seen, Brightness.dark);
      expect(find.byType(HubBackdrop), findsOneWidget);
    });
  });

  group('HubProgressBar', () {
    testWidgets('按比例填充；撑满一行；读屏读百分比', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHub(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 300, child: HubProgressBar(value: 0.4)),
        ),
      );
      final fill = tester.getSize(
        find.descendant(
          of: find.byType(FractionallySizedBox),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect(fill.width, closeTo(120, 0.5));
      expect(
        tester.getSize(find.byType(HubProgressBar)).width,
        300,
        reason: '没有填充的底也撑满',
      );
      expect(find.bySemanticsLabel('40%'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('值是 0 时底仍然看得见', (tester) async {
      await pumpHub(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 300, child: HubProgressBar(value: 0)),
        ),
      );
      expect(tester.getSize(find.byType(HubProgressBar)).width, 300);
    });
  });

  group('HubHeroBlock：按高度取舍', () {
    Widget hero(double height) => Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 460,
        height: height,
        child: HubHeroBlock(
          caption: 'AI 为你选好的下一步',
          tag: const HubPill(label: '为你精选'),
          title: '相似三角形',
          lines: const ['理由一', '理由二'],
          meta: '6 题 · 约 12 分钟',
          ring: const HubMasteryRing(value: 0.3),
          art: const AssetSlot(ArtSlots.homeNextStep),
          actions: const HubActionPill(label: '开始'),
          onTap: () {},
        ),
      ),
    );

    testWidgets('很高：保留提供的内容与行动，未就绪插图不占位', (tester) async {
      await pumpHub(tester, hero(620));
      for (final text in [
        'AI 为你选好的下一步',
        '为你精选',
        '相似三角形',
        '理由一',
        '理由二',
        '6 题 · 约 12 分钟',
        '开始',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byType(HubMasteryRing), findsOneWidget);
      expect(find.byType(AssetSlot), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('矮一些：先去掉插图，再去掉环，再去掉小字、理由', (tester) async {
      await pumpHub(tester, hero(360));
      expect(find.byType(AssetSlot), findsNothing);
      expect(find.text('相似三角形'), findsOneWidget);
      expect(find.text('开始'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await pumpHub(tester, hero(AppSizes.hubHeroMinHeight));
      expect(find.byType(AssetSlot), findsNothing);
      expect(find.byType(HubMasteryRing), findsNothing);
      expect(find.text('相似三角形'), findsOneWidget);
      expect(find.text('开始'), findsOneWidget, reason: '行动胶囊永远在');
      expect(tester.takeException(), isNull);
    });

    testWidgets('最矮（舞台装不下时块保持最小高度）× "特大"字号：不溢出', (tester) async {
      await pumpHub(
        tester,
        hero(AppSizes.hubHeroMinHeight * 1.3),
        scaler: const TextScaler.linear(1.3),
      );
      expect(find.text('开始'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('点整块触发回调，有 press 的反馈（整页的主按钮）', (tester) async {
      final recorder = RecordedFeedback();
      var taps = 0;
      await pumpHub(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 460,
            height: 400,
            child: HubHeroBlock(
              title: '继续',
              actions: const HubActionPill(label: '继续'),
              onTap: () => taps++,
            ),
          ),
        ),
        feedback: recorder,
      );
      await tapAndWait(tester, find.text('继续').last);
      expect(taps, 1);
      expect(recorder.events, [FeedbackEvent.press]);
    });

    testWidgets('没有行动（"今天做完了"）：只有标题和说明，不出错', (tester) async {
      await pumpHub(
        tester,
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 460,
            height: 300,
            child: HubHeroBlock(
              hue: HubHue.emerald,
              title: '今天都做完了',
              body: '休息一下，让眼睛放松放松。',
            ),
          ),
        ),
      );
      expect(find.text('今天都做完了'), findsOneWidget);
      expect(find.text('休息一下，让眼睛放松放松。'), findsOneWidget);
      expect(find.byType(HubActionPill), findsNothing);
    });
  });

  group('HubPill：选中态', () {
    testWidgets('选中的玻璃更亮、字加粗，读屏报告已选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHub(
        tester,
        Row(
          children: [
            HubPill(glass: true, selected: true, label: '七年级', onTap: () {}),
            HubPill(glass: true, label: '八年级', onTap: () {}),
          ],
        ),
      );
      expect(styleOf(tester, find.text('七年级')).fontWeight, FontWeight.w700);
      expect(
        semanticsOf(
          tester,
          find.bySemanticsLabel('七年级'),
        ).flagsCollection.isSelected.toBoolOrNull(),
        isTrue,
      );
      expect(
        semanticsOf(
          tester,
          find.bySemanticsLabel('八年级'),
        ).flagsCollection.isSelected.toBoolOrNull(),
        isFalse,
      );
      Color? fillOf(String label) => fillColorOf(
        tester,
        find.ancestor(of: find.text(label), matching: find.byType(HubPill)),
      );
      expect(fillOf('七年级'), HubPalette.selectedFill);
      expect(fillOf('八年级'), HubPalette.glassFill);
      handle.dispose();
    });
  });

  group('HubGlassCard', () {
    testWidgets('玻璃底、超椭圆、没有描边；点一下有回调；选中时底更亮', (tester) async {
      var taps = 0;
      await pumpHub(
        tester,
        Column(
          children: [
            HubGlassCard(onTap: () => taps++, child: const Text('一行')),
            const HubGlassCard(selected: true, child: Text('选中的')),
            const HubGlassCard(child: Text('只是展示')),
          ],
        ),
      );
      ShapeDecoration decorationOf(String label) =>
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: find.text(label),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      final plain = decorationOf('一行');
      expect(plain.color, HubPalette.glassFill);
      expect(plain.shape, isA<RoundedSuperellipseBorder>());
      expect((plain.shape as RoundedSuperellipseBorder).side, BorderSide.none);
      expect(decorationOf('选中的').color, HubPalette.selectedFill);
      expect(
        (decorationOf('选中的').shape as RoundedSuperellipseBorder).side,
        BorderSide.none,
      );

      await tapAndWait(tester, find.text('一行'));
      expect(taps, 1);
      await tapAndWait(tester, find.text('只是展示'));
      expect(taps, 1);
    });
  });

  group('HubPanel', () {
    ShapeDecoration decorationOf(WidgetTester tester, String label) =>
        tester
                .widget<DecoratedBox>(
                  find
                      .ancestor(
                        of: find.text(label),
                        matching: find.byType(DecoratedBox),
                      )
                      .first,
                )
                .decoration
            as ShapeDecoration;

    testWidgets('三种质地：玻璃 / 深色玻璃 / 前层面板；都是超椭圆、没有描边，三者的装饰上都没有模糊投影', (
      tester,
    ) async {
      await pumpHub(
        tester,
        const Column(
          children: [
            HubPanel(child: Text('玻璃')),
            HubPanel(style: HubPanelStyle.deep, child: Text('深色')),
            HubPanel(style: HubPanelStyle.overlay, child: Text('前层')),
          ],
        ),
      );
      final glass = decorationOf(tester, '玻璃');
      final deep = decorationOf(tester, '深色');
      final overlay = decorationOf(tester, '前层');
      expect(glass.color, HubPalette.glassFill);
      expect(deep.color, HubPalette.panelFill);
      expect(overlay.color, HubPalette.overlayFill);
      for (final d in [glass, deep, overlay]) {
        expect(d.shape, isA<RoundedSuperellipseBorder>());
        expect((d.shape as RoundedSuperellipseBorder).side, BorderSide.none);
      }
      expect(glass.shadows, anyOf(isNull, isEmpty));
      expect(deep.shadows, anyOf(isNull, isEmpty));
      expect(
        overlay.shadows,
        anyOf(isNull, isEmpty),
        reason: '前层的投影是几层实心形状叠出来的，不是带模糊的 BoxShadow',
      );
      // 前层的圆角比底下的块小：内层不大于外层
      expect(
        (overlay.shape as RoundedSuperellipseBorder).borderRadius,
        AppRadii.card,
      );
      expect(
        (deep.shape as RoundedSuperellipseBorder).borderRadius,
        AppRadii.panel,
      );
    });

    testWidgets('内容按形状裁剪（ClipRSuperellipse）', (tester) async {
      await pumpHub(tester, const HubPanel(child: Text('内容')));
      expect(find.byType(ClipRSuperellipse), findsOneWidget);
    });
  });
}
