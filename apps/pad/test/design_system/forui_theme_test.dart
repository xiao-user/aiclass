// forui 主题是设计令牌的"翻译"：令牌改了它要跟着变，forui 升级后映射不能悄悄走样。
import 'dart:async';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/forui/forui_theme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import 'design_harness.dart';

void main() {
  for (final brightness in Brightness.values) {
    final material = brightness == Brightness.light
        ? AppTheme.light()
        : AppTheme.dark();
    final scheme = material.colorScheme;
    final colors = material.extension<AppColors>()!;
    final forui = AppForuiTheme.of(material);

    group('forui 主题（${brightness.name}）', () {
      test('颜色来自 ColorScheme 和 AppColors', () {
        final c = forui.colors;
        expect(c.brightness, brightness);
        expect(c.background, scheme.surface);
        expect(c.foreground, scheme.onSurface);
        expect(c.primary, scheme.primary);
        expect(c.primaryForeground, scheme.onPrimary);
        expect(c.border, scheme.outlineVariant);
        expect(c.card, colors.block, reason: '弹层、菜单的底就是"块"这一层');
        expect(c.muted, scheme.surfaceContainerHigh);
        expect(c.mutedForeground, scheme.onSurfaceVariant);
        expect(c.barrier, colors.scrim, reason: '遮罩颜色来自 AppColors');
      });

      test('弹出菜单：底是"块"，轻阴影，不描边', () {
        final menu = forui.popoverMenuStyle;
        final outer = menu.decoration as ShapeDecoration;
        final group = menu.itemGroupStyle.decoration as ShapeDecoration;
        for (final decoration in [outer, group]) {
          expect(decoration.color, colors.block);
          expect(
            (decoration.shape as RoundedSuperellipseBorder).side,
            BorderSide.none,
          );
        }
        expect(outer.shadows, isNotEmpty);
      });

      test('红色只给不可恢复的操作：destructive 和 error 是 ColorScheme 的 error', () {
        expect(forui.colors.destructive, scheme.error);
        expect(forui.colors.error, scheme.error);
        expect(forui.colors.primary, isNot(scheme.error));
      });

      test('断点沿用窗口档位', () {
        expect(forui.breakpoints.sm, AppBreakpoints.medium);
        expect(forui.breakpoints.md, AppBreakpoints.expanded);
        expect(forui.breakpoints.lg, AppBreakpoints.large);
      });

      test('字号取自字号表：xs 14、sm 16、md 18、xl 22，行高不小于 1.5 的正文档', () {
        final body = forui.typography.body;
        expect(body.xs.fontSize, AppFontSizes.bodySmall);
        expect(body.sm.fontSize, AppFontSizes.bodyMedium);
        expect(body.md.fontSize, AppFontSizes.bodyLarge);
        expect(body.xl.fontSize, AppFontSizes.titleLarge);
        for (final style in [body.xs, body.sm, body.md]) {
          expect(style.height, greaterThanOrEqualTo(1.5));
        }
      });

      test('圆角取自 AppRadii：控件 12、卡片 16、面板 24、胶囊', () {
        final r = forui.style.borderRadius;
        expect(r.md, AppRadii.control);
        expect(r.lg, AppRadii.card);
        expect(r.xl, AppRadii.panel);
        expect(r.pill, AppRadii.pill);
        expect(forui.style.borderWidth, AppSizes.borderThin);
      });

      test('尺寸档：输入框 56，列表行 48 / 56，满足触控尺寸', () {
        final sizes = forui.style.sizes;
        expect(sizes.field.lg, AppSizes.buttonLarge);
        expect(sizes.field.md, AppSizes.buttonMedium);
        expect(sizes.item, AppSizes.minTouchTarget);
        expect(sizes.tile, AppSizes.buttonLarge);
      });

      test('按压反馈：100 ms，全局不做横向或竖向缩放', () {
        for (final style in [forui.tappableStyle, forui.style.tappableStyle]) {
          expect(style.pressedEnterDuration, AppMotion.instant);
          expect(style.pressedExitDuration, AppMotion.instant);
          expect(style.motion.bounceDownDuration, AppMotion.instant);
          expect(style.motion.bounceUpDuration, AppMotion.instant);
          expect(style.motion.bounceFloor, isNull);
          expect(style.motion.bounceTween.transform(1), 1);
          expect(style.motion.bounceTween.transform(0), 1);
        }
      });
    });
  }

  testWidgets('AppDesignScope 把当前 Material 主题翻译给整棵子树，切换明暗时跟着换', (tester) async {
    late FThemeData seen;
    Widget app(Brightness brightness) => designApp(
      Builder(
        builder: (context) {
          seen = context.theme;
          return const SizedBox();
        },
      ),
      brightness: brightness,
    );
    await tester.pumpWidget(app(Brightness.light));
    expect(seen.colors.brightness, Brightness.light);
    expect(seen.colors.primary, AppTheme.light().colorScheme.primary);

    await tester.pumpWidget(app(Brightness.dark));
    await tester.pumpAndSettle();
    expect(seen.colors.brightness, Brightness.dark);
    expect(seen.colors.primary, AppTheme.dark().colorScheme.primary);
  });

  testWidgets('AppDarkScope：整棵子树固定用深色，不随外面的浅色变化', (tester) async {
    late FThemeData inner;
    late Brightness materialInner;
    await tester.pumpWidget(
      designApp(
        AppDarkScope(
          child: Builder(
            builder: (context) {
              inner = context.theme;
              materialInner = context.colors.brightness;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(materialInner, Brightness.dark);
    expect(inner.colors.brightness, Brightness.dark);
    expect(inner.colors.background, AppTheme.dark().colorScheme.surface);
  });

  testWidgets('提示条宿主在导航器之上：页面跳转后提示条还在', (tester) async {
    await tester.pumpWidget(designApp(const Text('第一页')));
    final first = tester.element(find.text('第一页'));
    showAppToast(first, '已保存', tone: AppTone.success);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('已保存'), findsOneWidget);

    // 跳到另一个页面：提示条不属于任何一个页面，不会跟着消失
    unawaited(
      Navigator.of(first).push(
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => const Text('第二页')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('第二页'), findsOneWidget);
    expect(find.text('已保存'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('已保存'), findsNothing, reason: '4 秒后自己消失');
  });
}
