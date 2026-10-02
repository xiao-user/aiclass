import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

      test('中文正文行高不小于 1.5', () {
        final t = theme.textTheme;
        for (final style in [t.bodyLarge, t.bodyMedium, t.bodySmall]) {
          expect(style!.height, greaterThanOrEqualTo(1.5));
        }
      });

      test('按钮主题：主按钮 56，文字按钮和图标按钮 48', () {
        double minHeight(ButtonStyle? style) =>
            style!.minimumSize!.resolve({})!.height;
        expect(minHeight(theme.filledButtonTheme.style), AppSizes.buttonLarge);
        expect(
          minHeight(theme.outlinedButtonTheme.style),
          AppSizes.buttonLarge,
        );
        expect(minHeight(theme.textButtonTheme.style), AppSizes.buttonMedium);
        expect(
          theme.iconButtonTheme.style!.minimumSize!.resolve({})!.shortestSide,
          AppSizes.minTouchTarget,
        );
        expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
      });

      test('弹窗、面板、菜单、提示条用统一的圆角', () {
        expect(
          (theme.dialogTheme.shape! as RoundedRectangleBorder).borderRadius,
          AppRadii.panel,
        );
        expect(
          (theme.bottomSheetTheme.shape! as RoundedRectangleBorder)
              .borderRadius,
          AppRadii.sheet,
        );
        expect(
          (theme.popupMenuTheme.shape! as RoundedRectangleBorder).borderRadius,
          AppRadii.control,
        );
        expect(
          (theme.snackBarTheme.shape! as RoundedRectangleBorder).borderRadius,
          AppRadii.control,
        );
        expect(
          (theme.cardTheme.shape! as RoundedRectangleBorder).borderRadius,
          AppRadii.card,
        );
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

      test('数字角标是品牌蓝，不是红色（红色只留给不可恢复的操作）', () {
        expect(theme.badgeTheme.backgroundColor, theme.colorScheme.primary);
        expect(
          theme.badgeTheme.backgroundColor,
          isNot(theme.colorScheme.error),
        );
        expect(theme.badgeTheme.textColor, theme.colorScheme.onPrimary);
      });

      test('遮罩颜色来自 AppColors', () {
        expect(
          theme.dialogTheme.barrierColor,
          theme.extension<AppColors>()!.scrim,
        );
        expect(
          theme.bottomSheetTheme.modalBarrierColor,
          theme.extension<AppColors>()!.scrim,
        );
      });

      test('Material 派生的 tertiary 已被"总结"紫取代（不是粉色）', () {
        final colors = theme.extension<AppColors>()!;
        expect(theme.colorScheme.tertiary, colors.summary);
        expect(theme.colorScheme.tertiaryContainer, colors.summaryContainer);
      });
    });
  }

  testWidgets('标签（筛选块、快捷回复）高度不小于 40', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: Wrap(
              children: [
                ChoiceChip(
                  key: const Key('choice'),
                  label: const Text('全部'),
                  selected: true,
                  onSelected: (_) {},
                ),
                ActionChip(
                  key: const Key('action'),
                  label: const Text('换个说法'),
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final key in const [Key('choice'), Key('action')]) {
      expect(
        tester.getSize(find.byKey(key)).height,
        greaterThanOrEqualTo(AppSizes.chipHeight),
        reason: '$key',
      );
    }
  });
}
