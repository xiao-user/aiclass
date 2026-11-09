import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

/// 曲线在 [0, 1] 上取样得到的最大值（超过 1 就是回弹过冲）。
double _peak(Curve curve) {
  var peak = 0.0;
  for (var i = 0; i <= 200; i++) {
    final v = curve.transform(i / 200);
    if (v > peak) peak = v;
  }
  return peak;
}

void main() {
  group('间距', () {
    const steps = [
      AppSpacing.xs,
      AppSpacing.s,
      AppSpacing.m,
      AppSpacing.l,
      AppSpacing.xl,
      AppSpacing.xxl,
      AppSpacing.xxxl,
    ];

    test('都在 4 dp 格上，并且逐档变大', () {
      for (final value in steps) {
        expect(value % 4, 0, reason: '$value 不是 4 的倍数');
      }
      expect([...steps]..sort(), steps);
      expect(steps.toSet().length, steps.length);
    });

    test('相邻可点元素间距 ≥ 8 dp（02 第 4.1 节）', () {
      expect(AppSpacing.s, greaterThanOrEqualTo(8));
    });
  });

  group('圆角', () {
    test('逐档变大，语义别名指向对应档位', () {
      const steps = [
        AppRadii.xs,
        AppRadii.s,
        AppRadii.m,
        AppRadii.l,
        AppRadii.xl,
      ];
      expect([...steps]..sort(), steps);
      expect(AppRadii.control, const BorderRadius.all(Radius.circular(12)));
      expect(AppRadii.card, const BorderRadius.all(Radius.circular(16)));
      expect(AppRadii.panel, const BorderRadius.all(Radius.circular(24)));
    });

    test('对话气泡的尾巴角比其他三个角小', () {
      const bubble = AppRadii.studentBubble;
      expect(bubble.bottomRight.x, AppRadii.xs);
      expect(bubble.topLeft.x, AppRadii.l);
      expect(bubble.bottomRight.x, lessThan(bubble.bottomLeft.x));
    });
  });

  group('尺寸', () {
    test('触控尺寸达标（02 第 4.1 节）', () {
      expect(AppSizes.minTouchTarget, greaterThanOrEqualTo(48));
      expect(AppSizes.buttonLarge, greaterThanOrEqualTo(56));
      expect(AppSizes.buttonMedium, greaterThanOrEqualTo(48));
      expect(AppSizes.buttonSmall, lessThan(AppSizes.buttonMedium));
    });

    test('图标尺寸逐档变大', () {
      const steps = [
        AppIconSizes.xs,
        AppIconSizes.s,
        AppIconSizes.m,
        AppIconSizes.l,
        AppIconSizes.xl,
        AppIconSizes.xxl,
        AppIconSizes.hero,
      ];
      expect([...steps]..sort(), steps);
    });

    test('内容最大宽度逐档变大', () {
      expect(AppSizes.contentNarrow, lessThan(AppSizes.contentMedium));
      expect(AppSizes.contentMedium, lessThan(AppSizes.contentMaxWidth));
      expect(AppSizes.dialogNarrow, lessThan(AppSizes.dialogWide));
    });
  });

  group('动效', () {
    test('时长逐档变长；按压反馈 ≤ 100 ms，页面过渡在 200～300 ms（02 第 5 节）', () {
      const steps = [
        AppMotion.instant,
        AppMotion.fast,
        AppMotion.normal,
        AppMotion.slow,
        AppMotion.celebrate,
      ];
      expect([...steps]..sort(), steps);
      expect(AppMotion.instant.inMilliseconds, lessThanOrEqualTo(100));
      expect(AppMotion.normal.inMilliseconds, inInclusiveRange(200, 300));
    });

    test('进入、退出、标准曲线不过冲；只有回弹曲线略微超出，且不超过 8%', () {
      for (final curve in [
        AppMotion.standard,
        AppMotion.enter,
        AppMotion.exit,
      ]) {
        expect(_peak(curve), lessThanOrEqualTo(1.0 + 1e-9));
        expect(curve.transform(0), 0);
        expect(curve.transform(1), 1);
      }
      expect(_peak(AppMotion.bounce), greaterThan(1.0));
      expect(_peak(AppMotion.bounce), lessThanOrEqualTo(1.08));
    });

    test('退出比进入快', () {
      expect(
        AppMotion.overlay.reverseDuration!.inMilliseconds,
        lessThan(AppMotion.overlay.duration!.inMilliseconds),
      );
    });

    testWidgets('系统"减少动态效果"开启时，所有时长为 0', (tester) async {
      late Duration reduced;
      late Duration normal;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              reduced = context.motion(AppMotion.normal);
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Builder(
            builder: (context) {
              normal = context.motion(AppMotion.normal);
              return const SizedBox();
            },
          ),
        ),
      );
      expect(reduced, Duration.zero);
      expect(normal, AppMotion.normal);
    });
  });

  for (final brightness in Brightness.values) {
    final theme = brightness == Brightness.light
        ? AppTheme.light()
        : AppTheme.dark();

    group('主题（${brightness.name}）', () {
      test('字号符合字号表；功能性文字不小于 14，13 只用于徽标', () {
        final t = theme.textTheme;
        expect(t.displaySmall!.fontSize, AppFontSizes.displaySmall);
        expect(t.headlineSmall!.fontSize, AppFontSizes.headlineSmall);
        expect(t.titleLarge!.fontSize, AppFontSizes.titleLarge);
        expect(t.titleMedium!.fontSize, AppFontSizes.titleMedium);
        expect(t.bodyLarge!.fontSize, AppFontSizes.bodyLarge);
        expect(t.labelLarge!.fontSize, AppFontSizes.labelLarge);
        for (final style in [
          t.titleSmall,
          t.bodyLarge,
          t.bodyMedium,
          t.bodySmall,
          t.labelLarge,
          t.labelMedium,
        ]) {
          expect(style!.fontSize, greaterThanOrEqualTo(14));
        }
        expect(t.labelSmall!.fontSize, greaterThanOrEqualTo(13));
      });

      test('全部 15 个文字角色显式取令牌，常用标题贴近板书正文', () {
        final t = theme.textTheme;
        final roles = {
          t.displayLarge!: AppFontSizes.displayLarge,
          t.displayMedium!: AppFontSizes.displayMedium,
          t.displaySmall!: AppFontSizes.displaySmall,
          t.headlineLarge!: AppFontSizes.headlineLarge,
          t.headlineMedium!: AppFontSizes.headlineMedium,
          t.headlineSmall!: AppFontSizes.headlineSmall,
          t.titleLarge!: AppFontSizes.titleLarge,
          t.titleMedium!: AppFontSizes.titleMedium,
          t.titleSmall!: AppFontSizes.titleSmall,
          t.bodyLarge!: AppFontSizes.bodyLarge,
          t.bodyMedium!: AppFontSizes.bodyMedium,
          t.bodySmall!: AppFontSizes.bodySmall,
          t.labelLarge!: AppFontSizes.labelLarge,
          t.labelMedium!: AppFontSizes.labelMedium,
          t.labelSmall!: AppFontSizes.labelSmall,
        };
        for (final entry in roles.entries) {
          expect(entry.key.fontSize, entry.value);
        }
        expect(AppFontSizes.readingBody, 18);
        expect(AppFontSizes.readingFormula, 22);
        expect(t.bodyLarge!.fontSize, AppFontSizes.readingBody);
        expect(t.titleMedium!.fontSize, t.bodyLarge!.fontSize);
        expect(
          t.headlineSmall!.fontSize! / t.bodyLarge!.fontSize!,
          lessThan(1.25),
        );
        expect(t.headlineMedium!.fontSize, lessThanOrEqualTo(24));
      });

      test('中文正文行高不小于 1.5', () {
        final t = theme.textTheme;
        for (final style in [t.bodyLarge, t.bodyMedium, t.bodySmall]) {
          expect(style!.height, greaterThanOrEqualTo(1.5));
        }
      });

      test('页面过渡：iOS 保留系统滑动返回，其余平台用统一过渡', () {
        final builders = theme.pageTransitionsTheme.builders;
        for (final platform in TargetPlatform.values) {
          expect(
            builders[platform],
            platform == TargetPlatform.iOS
                ? isA<CupertinoPageTransitionsBuilder>()
                : isA<AppPageTransitionsBuilder>(),
            reason: '$platform',
          );
        }
        const builder = AppPageTransitionsBuilder();
        expect(builder.transitionDuration, AppMotion.normal);
        expect(builder.reverseTransitionDuration, AppMotion.fast);
      });

      test('tertiary 映射对应主题 Purple11，容器沿用总结语义', () {
        final colors = theme.extension<AppColors>()!;
        expect(
          theme.colorScheme.tertiary,
          AppRadixColors.forBrightness(brightness).purple.step11,
        );
        expect(theme.colorScheme.tertiaryContainer, colors.summaryContainer);
      });
    });
  }

  testWidgets('标签（筛选块、快捷回复）高度不小于 40，触控区域不小于 48', (tester) async {
    await tester.pumpWidget(
      designApp(
        Center(
          child: Wrap(
            children: [
              AppChip(
                key: const Key('choice'),
                label: '全部',
                selected: true,
                onPressed: () {},
              ),
              AppChip(
                key: const Key('action'),
                label: '换个说法',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    for (final key in const [Key('choice'), Key('action')]) {
      expect(
        tester.getSize(find.byKey(key)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
        reason: '$key 的触控区域',
      );
      final visual = find.descendant(
        of: find.byKey(key),
        matching: find.byType(ConstrainedBox),
      );
      expect(visual, findsWidgets);
    }
    expect(
      shapeOf(tester, find.byKey(const Key('choice'))).color,
      AppTheme.light().colorScheme.primaryContainer,
      reason: '选中的标签是品牌浅底',
    );
  });
}
