import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  group('选项块', () {
    Future<void> pumpTile(
      WidgetTester tester,
      OptionVisual visual, {
      VoidCallback? onTap,
      bool roomy = false,
    }) => tester.pumpWidget(
      designApp(
        Center(
          child: SizedBox(
            width: 480,
            child: AppOptionTile(
              letter: 'B',
              content: const Text('选项内容'),
              visual: visual,
              onTap: onTap,
              semanticsLabel: 'B，选项内容',
              roomy: roomy,
            ),
          ),
        ),
      ),
    );

    testWidgets('能点；点了回调', (tester) async {
      var taps = 0;
      await pumpTile(tester, OptionVisual.idle, onTap: () => taps++);
      await tester.tap(find.text('选项内容'));
      expect(taps, 1);
    });

    testWidgets('普通与大选项：未选、选中和按压时本体与厚度层轮廓一致', (tester) async {
      for (final roomy in [false, true]) {
        for (final visual in [OptionVisual.idle, OptionVisual.selected]) {
          await pumpTile(tester, visual, roomy: roomy, onTap: () {});
          await tester.pumpAndSettle();
          void checkShapes() {
            final edge = tester.widget<DecoratedBox>(
              find.byKey(PressDepth.edgeKey),
            );
            final body = tester.widget<AnimatedContainer>(
              find
                  .descendant(
                    of: find.byType(AppOptionTile),
                    matching: find.byType(AnimatedContainer),
                  )
                  .first,
            );
            final face = (body.decoration as ShapeDecoration).shape;
            final base = (edge.decoration as ShapeDecoration).shape;
            expect(base, roomy ? AppShapes.panel : AppShapes.control);
            expect(AppShapes.radiusOf(face), AppShapes.radiusOf(base));
            expect(
              (face as RoundedSuperellipseBorder).side.color,
              (edge.decoration as ShapeDecoration).color,
            );
            if (visual == OptionVisual.selected) {
              expect(
                (edge.decoration as ShapeDecoration).color,
                Color.lerp(
                  AppTheme.light().colorScheme.primaryContainer,
                  AppColors.light.brandFill,
                  0.5,
                ),
              );
            }
          }

          checkShapes();
          final gesture = await tester.startGesture(
            tester.getCenter(find.byType(AppOptionTile)),
          );
          await tester.pump(const Duration(milliseconds: 150));
          checkShapes();
          await gesture.up();
          await tester.pumpAndSettle();
        }
      }
    });

    testWidgets('判分之后（对、错、退后）不能再点', (tester) async {
      for (final visual in [
        OptionVisual.correct,
        OptionVisual.wrong,
        OptionVisual.dimmed,
      ]) {
        var taps = 0;
        await pumpTile(tester, visual, onTap: () => taps++);
        await tester.tap(find.text('选项内容'), warnIfMissed: false);
        expect(taps, 0, reason: '$visual');
      }
    });

    testWidgets('没传 onTap 时不能点', (tester) async {
      await pumpTile(tester, OptionVisual.idle);
      // 不应该抛异常，也没有回调可触发
      await tester.tap(find.text('选项内容'));
    });

    testWidgets('字母徽章：未判分时显示字母', (tester) async {
      await pumpTile(tester, OptionVisual.idle, onTap: () {});
      expect(find.text('B'), findsOneWidget);
    });

    testWidgets('选中、答对、答错：实色字母徽章使用白字', (tester) async {
      for (final visual in [
        OptionVisual.selected,
        OptionVisual.correct,
        OptionVisual.wrong,
      ]) {
        await pumpTile(tester, visual, roomy: true);
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.text('B')).style?.color,
          AppPalette.paperWhite,
        );
      }
    });

    testWidgets('判分后字母换成图标：对是对勾，错是纠正图标（对错不只靠颜色）', (tester) async {
      await pumpTile(tester, OptionVisual.correct, onTap: () {});
      expect(find.text('B'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppOptionTile),
          matching: find.byType(CustomPaint),
        ),
        findsWidgets,
      );

      await pumpTile(tester, OptionVisual.wrong, onTap: () {});
      expect(find.byIcon(AppIcons.corrective), findsOneWidget);
      expect(find.text('B'), findsNothing);
    });

    testWidgets('无障碍：是按钮，选中时标为选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTile(tester, OptionVisual.selected, onTap: () {});
      expect(
        tester.getSemantics(find.byType(AppOptionTile)),
        matchesSemantics(
          label: 'B，选项内容',
          isButton: true,
          isSelected: true,
          isEnabled: true,
          hasEnabledState: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('答错抖一下，答对弹一下，之后回到原位', (tester) async {
      await pumpTile(tester, OptionVisual.selected, onTap: () {});
      final content = find.text('选项内容');
      final rest = tester.getTopLeft(content);
      await pumpTile(tester, OptionVisual.wrong);
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getTopLeft(content), isNot(rest));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.getTopLeft(content), rest);
    });
  });

  group('底部反馈条', () {
    Widget bar({AppTone tone = AppTone.success}) => designApp(
      Align(
        alignment: Alignment.bottomCenter,
        child: AppFeedbackBar(
          tone: tone,
          icon: AppIcons.success,
          title: '答对了',
          body: const Text('你自己想出来的'),
          actions: [AppButton.primary(label: '继续', onPressed: () {})],
        ),
      ),
    );

    testWidgets('从底部升起，最后落到屏幕底边', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pump(const Duration(milliseconds: 1));
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      // 刚出现时在屏幕下面（绘制位置，包括升起动画的位移）
      expect(
        tester.getTopLeft(find.text('答对了')).dy,
        greaterThan(screen.height - 20),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(
        tester.getBottomLeft(find.byType(AppFeedbackBar)).dy,
        closeTo(screen.height, 1),
      );
      // 条本身不高：只占内容那么多
      expect(tester.getSize(find.byType(AppFeedbackBar)).height, lessThan(200));
    });

    testWidgets('图标 + 标题 + 文字 + 按钮', (tester) async {
      await tester.pumpWidget(bar());
      await tester.pump(const Duration(seconds: 2));
      expect(find.byIcon(AppIcons.success), findsOneWidget);
      expect(find.text('答对了'), findsOneWidget);
      expect(find.text('你自己想出来的'), findsOneWidget);
      expect(find.text('继续'), findsOneWidget);
    });

    testWidgets('答错用纠正语气（珊瑚橙），不是红', (tester) async {
      await tester.pumpWidget(bar(tone: AppTone.corrective));
      await tester.pump(const Duration(seconds: 2));
      final context = tester.element(find.byType(AppFeedbackBar));
      final decoration = tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(AppFeedbackBar),
              matching: find.byType(DecoratedBox),
            ),
          )
          .map((b) => b.decoration)
          .whereType<ShapeDecoration>()
          .first;
      expect(decoration.color, context.tone(AppTone.corrective).container);
      expect(decoration.color, isNot(context.tone(AppTone.danger).container));
    });

    testWidgets('"减少动态效果"时直接就位', (tester) async {
      disableAnimationsFor(tester);
      await tester.pumpWidget(bar());
      await tester.pump();
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        tester.getBottomLeft(find.byType(AppFeedbackBar)).dy,
        closeTo(screen.height, 1),
      );
    });
  });

  group('分段进度条', () {
    testWidgets('工作区：当前题白60%、待答白30%，完成题保留语义色', (tester) async {
      await tester.pumpWidget(
        designApp(
          const SegmentedProgress(
            currentColor: AppStudyColors.current,
            trackColor: AppStudyColors.pending,
            segments: [
              SegmentState.current,
              SegmentState.pending,
              SegmentState.success,
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final colors = tester
          .widgetList<ColoredBox>(
            find.descendant(
              of: find.byType(SegmentedProgress),
              matching: find.byType(ColoredBox),
            ),
          )
          .map((box) => box.color);
      expect(
        colors,
        containsAll([
          AppStudyColors.current,
          AppStudyColors.pending,
          AppColors.light.success,
        ]),
      );
    });

    testWidgets('深色工作区可使用白色未完成轨道，完成段仍按结果着色', (tester) async {
      await tester.pumpWidget(
        designApp(
          const SegmentedProgress(
            trackColor: HubPalette.onHub,
            segments: [SegmentState.pending, SegmentState.success],
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      final colors = tester
          .widgetList<ColoredBox>(
            find.descendant(
              of: find.byType(SegmentedProgress),
              matching: find.byType(ColoredBox),
            ),
          )
          .map((box) => box.color);
      expect(colors.where((color) => color == HubPalette.onHub).length, 3);
      expect(colors, contains(AppColors.light.success));
    });

    testWidgets('每题一格，数量对', (tester) async {
      await tester.pumpWidget(
        designApp(
          const SegmentedProgress(
            segments: [
              SegmentState.success,
              SegmentState.corrective,
              SegmentState.current,
              SegmentState.pending,
            ],
            semanticsLabel: '进度',
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(ClipPath), findsNWidgets(4));
    });

    testWidgets('无障碍：读出做完了几题', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        designApp(
          const SegmentedProgress(
            segments: [
              SegmentState.success,
              SegmentState.helped,
              SegmentState.current,
              SegmentState.pending,
            ],
            semanticsLabel: '进度',
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byType(SegmentedProgress)),
        matchesSemantics(label: '进度', value: '2/4'),
      );
      handle.dispose();
    });

    testWidgets('做完一题，那一格弹簧式填满', (tester) async {
      Widget build(SegmentState s) => designApp(
        SizedBox(width: 200, child: SegmentedProgress(segments: [s])),
      );
      await tester.pumpWidget(build(SegmentState.current));
      double fill() => tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .widthFactor!;
      expect(fill(), 0);
      await tester.pumpWidget(build(SegmentState.success));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(const Duration(milliseconds: 120));
      expect(fill(), inExclusiveRange(0, 1.0001));
      await tester.pump(const Duration(seconds: 2));
      expect(fill(), 1);
    });
  });

  group('掌握度环', () {
    testWidgets('从旧值滚到新值，最后显示新值', (tester) async {
      await tester.pumpWidget(
        designApp(const Center(child: MasteryRing(value: 0.72, from: 0.4))),
      );
      expect(find.text('40%'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('72%'), findsOneWidget);
    });

    testWidgets('没有证据：空环，显示占位文字', (tester) async {
      await tester.pumpWidget(
        designApp(
          const Center(child: MasteryRing(value: null, emptyLabel: '未学')),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('未学'), findsOneWidget);
    });

    testWidgets('无障碍：读出百分比', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        designApp(const Center(child: MasteryRing(value: 0.5))),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(
        tester.getSemantics(find.byType(MasteryRing)),
        matchesSemantics(label: '50%'),
      );
      handle.dispose();
    });
  });
}
