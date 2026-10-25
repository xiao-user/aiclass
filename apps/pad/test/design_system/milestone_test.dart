import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

Future<void> pumpIn(
  WidgetTester tester,
  Widget child, {
  bool disableAnimations = false,
  Brightness brightness = Brightness.light,
}) {
  if (disableAnimations) disableAnimationsFor(tester);
  return tester.pumpWidget(
    designApp(Center(child: child), brightness: brightness),
  );
}

/// 徽章里的两层：外圈（第一个 Transform / Opacity）和徽章本体（第二个）。
({double ringScale, double ringOpacity, double scale, double opacity})
_badgeState(WidgetTester tester) {
  final transforms = tester
      .widgetList<Transform>(
        find.descendant(
          of: find.byType(MilestoneBadge),
          matching: find.byType(Transform),
        ),
      )
      .toList();
  final opacities = tester
      .widgetList<Opacity>(
        find.descendant(
          of: find.byType(MilestoneBadge),
          matching: find.byType(Opacity),
        ),
      )
      .toList();
  return (
    ringScale: transforms[0].transform.entry(0, 0),
    ringOpacity: opacities[0].opacity,
    scale: transforms[1].transform.entry(0, 0),
    opacity: opacities[1].opacity,
  );
}

void main() {
  group('MilestoneBadge', () {
    testWidgets('入场：徽章从小放大、淡入；外圈晚一点扩散；结束后外圈消失，动画会停', (tester) async {
      await pumpIn(tester, const MilestoneBadge());

      final start = _badgeState(tester);
      expect(start.scale, lessThan(0.7), reason: '一开始是小的');
      expect(start.opacity, lessThan(0.1));
      expect(start.ringOpacity, 0, reason: '外圈要等徽章出现之后才扩散');

      await tester.pump(AppMotion.celebrate * 0.5);
      final middle = _badgeState(tester);
      expect(middle.scale, greaterThan(0.9));
      expect(middle.opacity, 1);
      expect(middle.ringOpacity, greaterThan(0));
      expect(middle.ringScale, greaterThan(1));

      // 不循环：pumpAndSettle 能在有限时间内结束，而不是超时
      await tester.pumpAndSettle();
      final end = _badgeState(tester);
      expect(end.scale, closeTo(1, 1e-9));
      expect(end.opacity, 1);
      expect(end.ringOpacity, 0);
    });

    testWidgets('回弹不超过 8%', (tester) async {
      await pumpIn(tester, const MilestoneBadge());
      var peak = 0.0;
      for (var i = 0; i < 30; i++) {
        await tester.pump(AppMotion.celebrate ~/ 30);
        final scale = _badgeState(tester).scale;
        if (scale > peak) peak = scale;
      }
      expect(peak, lessThanOrEqualTo(1.08));
    });

    testWidgets('开启"减少动态效果"：第一帧就是最终样子，没有外圈', (tester) async {
      await pumpIn(tester, const MilestoneBadge(), disableAnimations: true);
      await tester.pump();
      final state = _badgeState(tester);
      expect(state.scale, 1);
      expect(state.opacity, 1);
      expect(state.ringOpacity, 0);
    });

    testWidgets('是装饰：不进入读屏；图标和语气可换', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpIn(
        tester,
        const MilestoneBadge(icon: AppIcons.star, tone: AppTone.hint),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.star), findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(AppIcons.star));
      expect(icon.color, AppColors.light.onHintContainer);
      expect(
        find.descendant(
          of: find.byType(MilestoneBadge),
          matching: find.byType(ExcludeSemantics),
        ),
        findsWidgets,
      );
      handle.dispose();
    });

    testWidgets('外圈扩散占用的空间已预留，不会顶开周围布局', (tester) async {
      await pumpIn(tester, const MilestoneBadge(diameter: 48));
      final before = tester.getSize(find.byType(MilestoneBadge));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(MilestoneBadge)), before);
      expect(before.width, greaterThan(48));
    });
  });

  group('MasteryMeter', () {
    List<Color> segments(WidgetTester tester) => tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .map((c) => (c.decoration! as ShapeDecoration).color!)
        .toList();

    Widget meter({int filled = 3, bool mastered = false, int steps = 6}) =>
        SizedBox(
          width: 300,
          child: MasteryMeter(
            steps: steps,
            filled: filled,
            mastered: mastered,
            semanticsLabel: '掌握进度',
          ),
        );

    testWidgets('每个复习间隔一段：走完几级就点亮几段', (tester) async {
      await pumpIn(tester, meter());
      await tester.pumpAndSettle();
      final theme = AppTheme.light();
      final colors = segments(tester);
      expect(colors.length, 6);
      expect(colors.take(3).toSet(), {theme.colorScheme.primary});
      expect(colors.skip(3).toSet(), {theme.colorScheme.surfaceContainerHigh});
    });

    testWidgets('已掌握：整条变成功绿，不管 filled 是多少', (tester) async {
      await pumpIn(tester, meter(filled: 2, mastered: true));
      await tester.pumpAndSettle();
      expect(segments(tester).toSet(), {AppColors.light.onSuccessContainer});
    });

    testWidgets('filled 超出总段数时不越界', (tester) async {
      await pumpIn(tester, meter(filled: 99));
      await tester.pumpAndSettle();
      expect(segments(tester).toSet(), {AppTheme.light().colorScheme.primary});
    });

    testWidgets('语义：读出"已走几段 / 共几段"', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpIn(tester, meter());
      await tester.pumpAndSettle();
      final node = tester.getSemantics(find.byType(MasteryMeter));
      expect(node.label, '掌握进度');
      expect(node.value, '3/6');
      handle.dispose();
    });

    testWidgets('每段高 8，段间距 4', (tester) async {
      await pumpIn(tester, meter());
      await tester.pumpAndSettle();
      final first = find.byType(AnimatedContainer).first;
      expect(tester.getSize(first).height, AppSizes.progressBarHeight);
      final second = find.byType(AnimatedContainer).at(1);
      expect(
        tester.getTopLeft(second).dx - tester.getTopRight(first).dx,
        AppSpacing.xs,
      );
    });
  });

  group('StatTile', () {
    testWidgets('普通：白底卡片 + 语气浅底图标；高亮：整块换成语气浅底', (tester) async {
      Future<Color?> cardColor(bool highlight) async {
        await pumpIn(
          tester,
          SizedBox(
            width: 300,
            child: StatTile(
              icon: AppIcons.trophy,
              value: '3',
              label: '新掌握',
              tone: AppTone.success,
              highlight: highlight,
            ),
          ),
        );
        await tester.pumpAndSettle();
        return shapeOf(tester, find.byType(AppCard)).color;
      }

      final theme = AppTheme.light();
      expect(await cardColor(false), theme.colorScheme.surfaceContainerLowest);
      expect(await cardColor(true), AppColors.light.successContainer);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('新掌握'), findsOneWidget);
    });
  });

  group('EmptyView / ErrorView', () {
    testWidgets('空状态：语气色圆底图标 + 说明 + 一个行动按钮', (tester) async {
      var acted = 0;
      await pumpIn(
        tester,
        EmptyView(
          icon: AppIcons.mistakes,
          title: '还没有错题',
          message: '拍一道不会的题试试？',
          actionLabel: '拍题问 AI',
          onAction: () => acted++,
        ),
      );
      expect(find.text('还没有错题'), findsOneWidget);
      expect(find.text('拍一道不会的题试试？'), findsOneWidget);
      await tester.tap(find.text('拍题问 AI'));
      await tester.pumpAndSettle();
      expect(acted, 1);
      expect(find.byType(AppButton), findsOneWidget);
    });

    testWidgets('主按钮下面可以再放一个次要操作（重试旁边的重拍）', (tester) async {
      var retried = 0;
      var retaken = 0;
      await pumpIn(
        tester,
        ErrorView(
          message: '网络好像断了',
          retryLabel: '重试',
          onRetry: () => retried++,
          secondaryLabel: '重拍',
          onSecondary: () => retaken++,
        ),
      );
      expect(find.byType(AppButton), findsNWidgets(2));
      await tester.tap(find.text('重拍'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect((retried, retaken), (1, 1));
    });

    testWidgets('错误状态用提示语气（琥珀），不是红色', (tester) async {
      await pumpIn(
        tester,
        ErrorView(message: '网络好像断了', retryLabel: '重试', onRetry: () {}),
      );
      final circle = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .firstWhere((d) => d.shape == BoxShape.circle);
      expect(circle.color, AppColors.light.hintContainer);
      expect(find.text('重试'), findsOneWidget);
    });
  });
}
