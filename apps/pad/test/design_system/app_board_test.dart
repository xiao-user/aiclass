import 'dart:math' as math;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'design_harness.dart';

double _linear(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _linear(c.r) + 0.7152 * _linear(c.g) + 0.0722 * _linear(c.b);

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// 一行里画底色的那一层：`AnimatedContainer` 里正在画的 `DecoratedBox`（渐变中的值在这里，
/// `AnimatedContainer.decoration` 是目标值）。
ShapeDecoration lineDecoration(WidgetTester tester) =>
    tester
            .widget<DecoratedBox>(
              find
                  .descendant(
                    of: find.descendant(
                      of: find.byType(AppBoardLine),
                      matching: find.byType(AnimatedContainer),
                    ),
                    matching: find.byType(DecoratedBox),
                  )
                  .first,
            )
            .decoration
        as ShapeDecoration;

Future<void> settle(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

void main() {
  group('AppBoardLine', () {
    testWidgets('板书基准不随标题缩小改变，错题正文与板书统一为 18，公式保留 22', (tester) async {
      double? questionSize;
      await pumpDesign(
        tester,
        Builder(
          builder: (context) {
            questionSize = AppMistakeStyle.question(context)?.fontSize;
            return const Column(
              children: [
                AppBoardLine(
                  content: '原题与讲解采用正常阅读字号',
                  quiet: true,
                  manuscript: true,
                ),
                AppBoardLine(
                  content: '2+3=5',
                  formula: true,
                  quiet: true,
                  manuscript: true,
                ),
              ],
            );
          },
        ),
      );
      await settle(tester);
      expect(questionSize, AppFontSizes.readingBody);
      final text = tester.widget<MathText>(find.byType(MathText).first);
      expect(text.style?.fontSize, AppFontSizes.readingBody);
      expect(
        tester.widget<MathLine>(find.byType(MathLine)).style?.fontSize,
        AppFontSizes.readingFormula,
      );
    });

    testWidgets('文字行用 MathText，公式行用 MathLine', (tester) async {
      await pumpDesign(
        tester,
        const Column(
          children: [
            AppBoardLine(content: r'设标价是 $x$ 元'),
            AppBoardLine(content: r'0.8x=96', formula: true),
          ],
        ),
      );
      await settle(tester);
      expect(find.byType(MathLine), findsOneWidget);
      expect(
        tester.widgetList<MathText>(find.byType(MathText)).single.source,
        r'设标价是 $x$ 元',
      );
      expect(find.byType(Math), findsOneWidget, reason: '整行公式；行内简单的 x 直接当文字排');
    });

    testWidgets('马克笔底色：亮着的深，讲过的浅，其余透明', (tester) async {
      Future<double> alpha({
        bool highlighted = false,
        bool spoken = false,
      }) async {
        await pumpDesign(
          tester,
          AppBoardLine(content: 'a', highlighted: highlighted, spoken: spoken),
        );
        await settle(tester);
        return lineDecoration(tester).color!.a;
      }

      expect(
        await alpha(highlighted: true),
        closeTo(AppBoardLine.highlightAlphaFor(Brightness.light), 0.01),
      );
      expect(
        await alpha(spoken: true),
        closeTo(AppBoardLine.spokenAlpha, 0.01),
      );
      expect(await alpha(), 0);
    });

    testWidgets('深色下亮着的黄底更淡，浅色字才看得清', (tester) async {
      await pumpDesign(
        tester,
        const AppBoardLine(content: 'a', highlighted: true),
        brightness: Brightness.dark,
      );
      await settle(tester);
      expect(
        lineDecoration(tester).color!.a,
        closeTo(AppBoardLine.highlightAlphaFor(Brightness.dark), 0.01),
      );
      expect(
        AppBoardLine.highlightAlphaFor(Brightness.dark),
        lessThan(AppBoardLine.highlightAlphaFor(Brightness.light)),
      );
    });

    testWidgets('亮着的用提示语气的黄，不用绿（绿表示答对）', (tester) async {
      await pumpDesign(
        tester,
        const AppBoardLine(content: 'a', highlighted: true),
      );
      await settle(tester);
      final context = tester.element(find.byType(AppBoardLine));
      final marker = context.tone(AppTone.hint).marker;
      final fill = lineDecoration(tester).color!;
      expect(fill.withValues(alpha: 1), marker.withValues(alpha: 1));
    });

    testWidgets('亮起来是渐变的，不是一下子跳过去', (tester) async {
      Widget line({required bool highlighted}) => Align(
        alignment: Alignment.topLeft,
        child: AppBoardLine(content: 'a', highlighted: highlighted),
      );
      await tester.pumpWidget(designApp(line(highlighted: false)));
      await settle(tester);
      await tester.pumpWidget(designApp(line(highlighted: true)));
      await tester.pump(const Duration(milliseconds: 60));
      final partway = lineDecoration(tester).color!.a;
      expect(partway, greaterThan(0));
      expect(
        partway,
        lessThan(AppBoardLine.highlightAlphaFor(Brightness.light)),
      );
      await settle(tester);
      expect(
        lineDecoration(tester).color!.a,
        closeTo(AppBoardLine.highlightAlphaFor(Brightness.light), 0.01),
      );
    });

    testWidgets('划线是一条线，圈起来是描边；两样可以同时有', (tester) async {
      Finder underline() => find.descendant(
        of: find.byType(AppBoardLine),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SizedBox &&
              w.height == AppSizes.borderStrong &&
              w.child is DecoratedBox,
        ),
      );
      BorderSide side(WidgetTester tester) =>
          ((lineDecoration(tester).shape) as OutlinedBorder).side;

      await pumpDesign(tester, const AppBoardLine(content: 'a'));
      await settle(tester);
      expect(underline(), findsNothing);
      expect(side(tester), BorderSide.none);

      await pumpDesign(
        tester,
        const AppBoardLine(content: 'a', underlined: true),
      );
      await settle(tester);
      expect(underline(), findsOneWidget);
      expect(side(tester), BorderSide.none);

      await pumpDesign(tester, const AppBoardLine(content: 'a', circled: true));
      await settle(tester);
      expect(underline(), findsNothing);
      expect(side(tester).width, AppSizes.borderStrong);

      await pumpDesign(
        tester,
        const AppBoardLine(content: 'a', underlined: true, circled: true),
      );
      await settle(tester);
      expect(underline(), findsOneWidget);
      expect(side(tester).width, AppSizes.borderStrong);
    });

    testWidgets('读屏：标签是这一行的内容，正在讲的多念 activeLabel', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(
        tester,
        const Column(
          children: [
            AppBoardLine(
              content: '进价 80 元',
              highlighted: true,
              activeLabel: '正在讲',
            ),
            AppBoardLine(content: '八折', activeLabel: '正在讲'),
          ],
        ),
      );
      await settle(tester);
      final active = tester.getSemantics(find.bySemanticsLabel('进价 80 元'));
      expect(active.value, '正在讲');
      final idle = tester.getSemantics(find.bySemanticsLabel('八折'));
      expect(idle.value, isEmpty);
      handle.dispose();
    });

    testWidgets('新出现的行淡入并轻轻上移', (tester) async {
      await pumpDesign(tester, const AppBoardLine(content: 'a'));
      await tester.pump(const Duration(milliseconds: 20));
      final opacity = tester.widget<Opacity>(
        find.descendant(
          of: find.byType(AppBoardLine),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, lessThan(1));
      expect(opacity.opacity, greaterThan(0));
      await settle(tester);
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byType(AppBoardLine),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        1,
      );
    });

    testWidgets('减少动态效果：直接出现，亮起也是一下子', (tester) async {
      disableAnimationsFor(tester);
      await pumpDesign(
        tester,
        const AppBoardLine(content: 'a', highlighted: true),
      );
      // 第一帧就是完全不透明的，不是先透明再跳出来
      expect(
        tester
            .widget<Opacity>(
              find.descendant(
                of: find.byType(AppBoardLine),
                matching: find.byType(Opacity),
              ),
            )
            .opacity,
        1,
      );
      await tester.pump();
      expect(
        lineDecoration(tester).color!.a,
        closeTo(AppBoardLine.highlightAlphaFor(Brightness.light), 0.01),
      );
    });

    testWidgets('字号放大到 130%、窄卡片里：公式缩小、文字换行，都不冲出去', (tester) async {
      await pumpDesign(
        tester,
        const Column(
          children: [
            AppBoardLine(
              content: r'x=\frac{-b\pm\sqrt{b^2-4ac}}{2a}=96\div0.8=120',
              formula: true,
            ),
            AppBoardLine(content: '这是一行比较长的说明文字，窄一点的卡片里要换行显示才放得下'),
          ],
        ),
        width: 240,
        textScaler: const TextScaler.linear(1.3),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      for (final line in find.byType(AppBoardLine).evaluate()) {
        final box = line.renderObject! as RenderBox;
        expect(box.size.width, lessThanOrEqualTo(240));
      }
    });

    for (final brightness in Brightness.values) {
      test('底色上的文字对比度 ≥ 4.5（${brightness.name}，四种卡片）', () {
        final theme = brightness == Brightness.light
            ? AppTheme.light()
            : AppTheme.dark();
        final scheme = theme.colorScheme;
        final colors = theme.extension<AppColors>()!;
        final marker = AppToneColors.resolve(
          AppTone.hint,
          scheme,
          colors,
        ).marker;
        final text = theme.textTheme.bodyLarge?.color ?? scheme.onSurface;
        for (final tone in [
          AppTone.neutral,
          AppTone.summary,
          AppTone.brand,
          AppTone.success,
        ]) {
          // 板书分组卡用语气的淡底（subtle，03 第 2.1 节「淡底」）
          final card = AppToneColors.resolve(tone, scheme, colors).subtle;
          for (final alpha in [
            AppBoardLine.highlightAlphaFor(brightness),
            AppBoardLine.spokenAlpha,
          ]) {
            final fill = Color.alphaBlend(
              marker.withValues(alpha: alpha),
              card,
            );
            expect(
              _contrast(text, fill),
              greaterThanOrEqualTo(4.5),
              reason: '$tone / alpha $alpha',
            );
          }
        }
      });
    }
  });

  group('AppBoardCard', () {
    testWidgets('标题和行；没有标题就没有标题行', (tester) async {
      await pumpDesign(
        tester,
        const AppBoardCard(
          tone: AppTone.brand,
          title: '第 1 步',
          children: [
            AppBoardLine(content: 'a'),
            AppBoardLine(content: 'b'),
          ],
        ),
      );
      await settle(tester);
      expect(find.text('第 1 步'), findsOneWidget);
      expect(find.byType(AppBoardLine), findsNWidgets(2));

      await pumpDesign(
        tester,
        const AppBoardCard(
          tone: AppTone.brand,
          children: [AppBoardLine(content: 'a')],
        ),
      );
      await settle(tester);
      expect(find.text('第 1 步'), findsNothing);
    });

    testWidgets('读屏：一张卡是一个分组，标签是标题', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(
        tester,
        const AppBoardCard(
          tone: AppTone.success,
          title: '结论',
          children: [AppBoardLine(content: '标价是 120 元')],
        ),
      );
      await settle(tester);
      expect(find.bySemanticsLabel('结论'), findsOneWidget);
      expect(find.bySemanticsLabel('标价是 120 元'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('底色按语气，用淡底：同一张卡换语气，底色跟着变', (tester) async {
      Future<Color> fill(AppTone tone) async {
        await pumpDesign(
          tester,
          AppBoardCard(
            tone: tone,
            children: const [AppBoardLine(content: 'a')],
          ),
        );
        await settle(tester);
        final context = tester.element(find.byType(AppBoardCard));
        final painted = shapeOf(tester, find.byType(AppBoardCard)).color;
        expect(painted, context.tone(tone).subtle, reason: '$tone 用淡底');
        expect(
          painted,
          isNot(context.tone(tone).container),
          reason: '$tone 不是普通底色',
        );
        return painted!;
      }

      final success = await fill(AppTone.success);
      final brand = await fill(AppTone.brand);
      expect(success, isNot(brand));
    });
  });

  group('MathLine', () {
    testWidgets('整条公式一个整体：放得下原样，放不下整体缩小，不换行', (tester) async {
      await pumpDesign(tester, const MathLine('x=96\\div0.8=120'), width: 400);
      await settle(tester);
      final wide = tester.getSize(find.byType(Math));
      expect(find.byType(FittedBox), findsOneWidget);

      await pumpDesign(tester, const MathLine('x=96\\div0.8=120'), width: 60);
      await settle(tester);
      final narrow = tester.getSize(find.byType(FittedBox));
      expect(narrow.width, lessThanOrEqualTo(60));
      expect(tester.getSize(find.byType(Math)), wide, reason: '公式本身没变，是外面缩了');
      expect(tester.takeException(), isNull);
    });

    testWidgets('太长的交给 MathText 换行，免得缩得太小', (tester) async {
      final long = List.filled(16, 'a+b').join('+'); // 远超 48 个字符
      expect(long.length, greaterThan(MathLine.wrapAbove));
      await pumpDesign(tester, MathLine(long), width: 200);
      await settle(tester);
      expect(find.byType(MathText), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('解析不了的公式：显示原文，不白屏', (tester) async {
      await pumpDesign(tester, const MathLine(r'\frac{1'));
      await settle(tester);
      expect(find.text(r'\frac{1'), findsOneWidget);
    });
  });
}
