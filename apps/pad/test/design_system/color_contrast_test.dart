import 'dart:math' as math;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 相对亮度与对比度。
double _linear(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color c) =>
    0.2126 * _linear(c.r) + 0.7152 * _linear(c.g) + 0.0722 * _linear(c.b);

double contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// 文字 4.5:1，图标和描边 3:1（WCAG AA，见 docs/product/02-pad-experience.md 第 10 节）。
const _text = 4.5;
const _graphic = 3.0;

void main() {
  for (final brightness in Brightness.values) {
    final theme = brightness == Brightness.light
        ? AppTheme.light()
        : AppTheme.dark();
    final scheme = theme.colorScheme;
    final colors = theme.extension<AppColors>()!;

    group('对比度（${brightness.name}）', () {
      test('每个语气：底色上的文字 ≥ 4.5，强调色 ≥ 3', () {
        for (final tone in AppTone.values) {
          final t = AppToneColors.resolve(tone, scheme, colors);
          expect(
            contrast(t.onContainer, t.container),
            greaterThanOrEqualTo(_text),
            reason: '$tone: onContainer / container',
          );
          if (tone != AppTone.brand) {
            expect(
              contrast(t.accent, t.container),
              greaterThanOrEqualTo(_graphic),
              reason: '$tone: accent / container',
            );
          }
        }
      });

      test('危险实心按钮的文字 ≥ 4.5', () {
        for (final tone in [AppTone.danger]) {
          final t = AppToneColors.resolve(tone, scheme, colors);
          expect(
            contrast(t.onSolid!, t.solid!),
            greaterThanOrEqualTo(_text),
            reason: '$tone: onSolid / solid',
          );
        }
      });

      test('选项字母徽章：选中、答对、答错底上的文字 ≥ 4.5', () {
        for (final tone in [
          AppTone.brand,
          AppTone.success,
          AppTone.corrective,
        ]) {
          final t = AppToneColors.resolve(tone, scheme, colors);
          expect(
            contrast(t.onMarker, t.marker),
            greaterThanOrEqualTo(_text),
            reason: '$tone: 字母徽章文字 / 强调底色',
          );
        }
      });

      test('只有 brand 和 danger 有实心色', () {
        for (final tone in AppTone.values) {
          final t = AppToneColors.resolve(tone, scheme, colors);
          final expectSolid = tone == AppTone.brand || tone == AppTone.danger;
          expect(t.solid != null, expectSolid, reason: '$tone');
        }
      });

      test('非品牌文字按钮和描边按钮放在页面底、卡片底上 ≥ 4.5', () {
        final surfaces = {
          'surface': scheme.surface,
          'surfaceContainerLowest': scheme.surfaceContainerLowest,
          'surfaceContainerLow': scheme.surfaceContainerLow,
        };
        for (final tone in AppTone.values) {
          // 用户指定品牌按钮使用鲜亮主题蓝；精确色值由按钮组件测试覆盖。
          if (tone == AppTone.brand) continue;
          for (final kind in [AppButtonKind.text, AppButtonKind.outlined]) {
            final (_, foreground) = AppButtonStyles.colorsOf(
              scheme: scheme,
              colors: colors,
              kind: kind,
              tone: tone,
            );
            for (final entry in surfaces.entries) {
              expect(
                contrast(foreground, entry.value),
                greaterThanOrEqualTo(_text),
                reason: '$kind/$tone 放在 ${entry.key} 上',
              );
            }
          }
        }
      });

      test('页面文字、次要文字、"AI 生成"标识 ≥ 4.5', () {
        final pairs = <String, (Color, Color)>{
          'onSurface / surface': (scheme.onSurface, scheme.surface),
          'onSurfaceVariant / surface': (
            scheme.onSurfaceVariant,
            scheme.surface,
          ),
          'onSurfaceVariant / surfaceContainerLow（输入框底）': (
            scheme.onSurfaceVariant,
            scheme.surfaceContainerLow,
          ),
          'onSurfaceVariant / surfaceContainerLowest（卡片底）': (
            scheme.onSurfaceVariant,
            scheme.surfaceContainerLowest,
          ),
          'aiBadge / 卡片底': (colors.aiBadge, scheme.surfaceContainerLowest),
          'aiBadge / 页面底': (colors.aiBadge, scheme.surface),
          'onStudentBubble / studentBubble': (
            colors.onStudentBubble,
            colors.studentBubble,
          ),
          'inkBlack / paper': (colors.inkBlack, colors.paper),
          'inkBlue / paper': (colors.inkBlue, colors.paper),
          'inkRed / paper': (colors.inkRed, colors.paper),
        };
        for (final entry in pairs.entries) {
          final (fg, bg) = entry.value;
          expect(
            contrast(fg, bg),
            greaterThanOrEqualTo(_text),
            reason: entry.key,
          );
        }
      });

      test('草稿纸弹层：笔迹在半透明的纸上（盖在最暗 / 最亮的内容上）仍 ≥ 3:1', () {
        expect(colors.scratchPaper.a, lessThan(1), reason: '弹层是半透明的');
        final inks = {
          'inkBlack': colors.inkBlack,
          'inkBlue': colors.inkBlue,
          'inkRed': colors.inkRed,
        };
        for (final under in const [Color(0xFF000000), Color(0xFFFFFFFF)]) {
          final paper = Color.alphaBlend(colors.scratchPaper, under);
          for (final entry in inks.entries) {
            expect(
              contrast(entry.value, paper),
              greaterThanOrEqualTo(_graphic),
              reason: '${entry.key} / scratchPaper 盖在 $under 上',
            );
          }
        }
      });

      test('描边和分隔的可见度', () {
        expect(
          contrast(scheme.outline, scheme.surface),
          greaterThanOrEqualTo(_graphic),
          reason: 'outline（描边按钮、输入框边）',
        );
      });
    });
  }

  test('遮罩：浅色 45%、深色 60% 的黑', () {
    expect(AppColors.light.scrim.a, closeTo(0.45, 0.01));
    expect(AppColors.dark.scrim.a, closeTo(0.6, 0.01));
  });

  test('品牌蓝：按钮白字按指定视觉，正文蓝保持 AA', () {
    expect(AppColors.light.onBrandFill, AppPalette.paperWhite);
    expect(
      contrast(AppPalette.brandInk, AppPalette.paperWhite),
      greaterThanOrEqualTo(_text),
    );
  });
}
