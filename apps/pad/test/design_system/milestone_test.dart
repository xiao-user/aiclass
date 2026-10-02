import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpIn(
  WidgetTester tester,
  Widget child, {
  bool disableAnimations = false,
  Brightness brightness = Brightness.light,
}) {
  return tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      builder: (context, page) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: disableAnimations),
        child: page!,
      ),
      home: Scaffold(body: Center(child: child)),
    ),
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
        const MilestoneBadge(icon: Icons.star_rounded, tone: AppTone.hint),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.star_rounded), findsOneWidget);
      final icon = tester.widget<Icon>(find.byIcon(Icons.star_rounded));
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

  group('AppProgressBar', () {
    double factorOf(WidgetTester tester) => tester
        .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .widthFactor!;

    Widget bar(double value, {AppTone tone = AppTone.brand}) => SizedBox(
      width: 300,
      child: AppProgressBar(value: value, tone: tone),
    );

    testWidgets('首次出现从 0 平滑填充到目标值', (tester) async {
      await pumpIn(tester, bar(0.5));
      expect(factorOf(tester), 0);
      await tester.pump(AppMotion.slow ~/ 2);
      expect(factorOf(tester), inExclusiveRange(0, 0.5));
      await tester.pumpAndSettle();
      expect(factorOf(tester), 0.5);
    });

    testWidgets('值变化时从当前位置平滑走向新值（每答完一题向前填充一段）', (tester) async {
      await pumpIn(tester, bar(0.2));
      await tester.pumpAndSettle();
      await pumpIn(tester, bar(0.8));
      await tester.pump(AppMotion.slow ~/ 2);
      expect(factorOf(tester), inExclusiveRange(0.2, 0.8));
      await tester.pumpAndSettle();
      expect(factorOf(tester), 0.8);
    });

    testWidgets('超出范围会被限制在 0～1；高度 8；胶囊形；语义里有百分比', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpIn(tester, bar(1.7));
      await tester.pumpAndSettle();
      expect(factorOf(tester), 1);
      expect(
        tester.getSize(find.byType(AppProgressBar)).height,
        AppSizes.progressBarHeight,
      );
      expect(tester.getSemantics(find.byType(AppProgressBar)).value, '100%');
      handle.dispose();
    });

    testWidgets('开启"减少动态效果"：立即到位', (tester) async {
      await pumpIn(tester, bar(0.6), disableAnimations: true);
      await tester.pump();
      expect(factorOf(tester), 0.6);
    });

    testWidgets('语气决定填充色：品牌蓝 / 成功绿', (tester) async {
      Color fillOf() {
        final boxes = tester.widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(FractionallySizedBox),
            matching: find.byType(DecoratedBox),
          ),
        );
        return (boxes.first.decoration as BoxDecoration).color!;
      }

      await pumpIn(tester, bar(0.5));
      await tester.pumpAndSettle();
      expect(fillOf(), AppTheme.light().colorScheme.primary);
      await pumpIn(tester, bar(0.5, tone: AppTone.success));
      await tester.pumpAndSettle();
      expect(fillOf(), AppColors.light.success);
    });
  });

  group('MasteryMeter', () {
    List<Color> segments(WidgetTester tester) => tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .map((c) => (c.decoration! as BoxDecoration).color!)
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
      expect(segments(tester).toSet(), {AppColors.light.success});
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
              icon: Icons.emoji_events_outlined,
              value: '3',
              label: '新掌握',
              tone: AppTone.success,
              highlight: highlight,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(AppCard),
                matching: find.byType(Material),
              )
              .first,
        );
        return material.color;
      }

      final theme = AppTheme.light();
      expect(await cardColor(false), theme.colorScheme.surfaceContainerLowest);
      expect(await cardColor(true), AppColors.light.successContainer);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('新掌握'), findsOneWidget);
    });
  });

  group('HeroActionCard', () {
    testWidgets('点击触发；按下时轻微缩小，松开恢复', (tester) async {
      var taps = 0;
      await pumpIn(
        tester,
        SizedBox(
          width: 600,
          child: HeroActionCard(
            icon: Icons.photo_camera_rounded,
            title: '拍题问 AI',
            subtitle: '卡住的题拍下来',
            onTap: () => taps++,
          ),
        ),
      );
      double scale() =>
          tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
      expect(scale(), 1);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('拍题问 AI')),
      );
      await tester.pump(AppMotion.instant);
      expect(scale(), 0.98);
      await gesture.up();
      await tester.pump(AppMotion.instant);
      expect(scale(), 1);
      expect(taps, 1);
    });

    testWidgets('至少 128 高、24 圆角、品牌蓝底；文字对比度足够（用 onPrimary，不带透明度）', (
      tester,
    ) async {
      await pumpIn(
        tester,
        SizedBox(
          width: 600,
          child: HeroActionCard(
            icon: Icons.photo_camera_rounded,
            title: '拍题问 AI',
            subtitle: '卡住的题拍下来',
            onTap: () {},
          ),
        ),
      );
      final theme = AppTheme.light();
      expect(
        tester.getSize(find.byType(HeroActionCard)).height,
        greaterThanOrEqualTo(AppSizes.heroActionHeight),
      );
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(HeroActionCard),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, theme.colorScheme.primary);
      expect(
        (material.shape! as RoundedRectangleBorder).borderRadius,
        AppRadii.panel,
      );
      final subtitle = tester.widget<Text>(find.text('卡住的题拍下来'));
      expect(subtitle.style!.color, theme.colorScheme.onPrimary);
    });

    testWidgets('深色主题下不用刺眼的亮蓝，改用柔和的品牌容器色（晚上写作业）', (tester) async {
      await pumpIn(
        tester,
        SizedBox(
          width: 600,
          child: HeroActionCard(
            icon: Icons.photo_camera_rounded,
            title: '拍题问 AI',
            subtitle: '卡住的题拍下来',
            onTap: () {},
          ),
        ),
        brightness: Brightness.dark,
      );
      final theme = AppTheme.dark();
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(HeroActionCard),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, theme.colorScheme.primaryContainer);
      expect(material.color, isNot(theme.colorScheme.primary));
      final title = tester.widget<Text>(find.text('拍题问 AI'));
      expect(title.style!.color, theme.colorScheme.onPrimaryContainer);
    });

    testWidgets('开启"减少动态效果"：按下不缩放', (tester) async {
      await pumpIn(
        tester,
        SizedBox(
          width: 600,
          child: HeroActionCard(
            icon: Icons.photo_camera_rounded,
            title: '拍题问 AI',
            subtitle: '卡住的题拍下来',
            onTap: () {},
          ),
        ),
        disableAnimations: true,
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('拍题问 AI')),
      );
      await tester.pump();
      // 按下后立即到位（时长为 0），且不会抛出动画相关异常
      expect(tester.takeException(), isNull);
      await gesture.up();
    });
  });

  group('EmptyView / ErrorView', () {
    testWidgets('空状态：语气色圆底图标 + 说明 + 一个行动按钮', (tester) async {
      var acted = 0;
      await pumpIn(
        tester,
        EmptyView(
          icon: Icons.menu_book_outlined,
          title: '还没有错题',
          message: '拍一道不会的题试试？',
          actionLabel: '拍题问 AI',
          onAction: () => acted++,
        ),
      );
      expect(find.text('还没有错题'), findsOneWidget);
      expect(find.text('拍一道不会的题试试？'), findsOneWidget);
      await tester.tap(find.text('拍题问 AI'));
      expect(acted, 1);
      expect(find.byType(FilledButton), findsOneWidget);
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
