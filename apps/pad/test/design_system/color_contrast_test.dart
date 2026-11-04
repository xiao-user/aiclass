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
          // 淡底（AI 输出里按类型分的块，Radix 2 阶）上的文字和图标同样要读得清
          expect(
            contrast(t.onContainer, t.subtle),
            greaterThanOrEqualTo(_text),
            reason: '$tone: onContainer / subtle（淡底）',
          );
          if (tone != AppTone.brand) {
            expect(
              contrast(t.accent, t.container),
              greaterThanOrEqualTo(_graphic),
              reason: '$tone: accent / container',
            );
            expect(
              contrast(t.accent, t.subtle),
              greaterThanOrEqualTo(_graphic),
              reason: '$tone: accent / subtle（淡底）',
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

      test('非品牌文字按钮放在页面底、画布、块、嵌入层上 ≥ 4.5', () {
        final surfaces = {
          'surface': scheme.surface,
          'canvas': colors.canvas,
          'block': colors.block,
          'inset': colors.inset,
        };
        for (final tone in AppTone.values) {
          // 用户指定品牌按钮使用鲜亮主题蓝；精确色值由按钮组件测试覆盖。
          if (tone == AppTone.brand) continue;
          for (final kind in [AppButtonKind.text]) {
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
          'onSurface / 画布': (scheme.onSurface, colors.canvas),
          'onSurface / 块': (scheme.onSurface, colors.block),
          'onSurface / 嵌入': (scheme.onSurface, colors.inset),
          'onSurfaceVariant / 画布': (scheme.onSurfaceVariant, colors.canvas),
          'onSurfaceVariant / 块（卡片底）': (scheme.onSurfaceVariant, colors.block),
          'onSurfaceVariant / 嵌入（输入框底）': (
            scheme.onSurfaceVariant,
            colors.inset,
          ),
          'aiBadge / 块': (colors.aiBadge, colors.block),
          'aiBadge / 嵌入': (colors.aiBadge, colors.inset),
          'aiBadge / 画布': (colors.aiBadge, colors.canvas),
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

      test('焦点环的可见度（描边只剩焦点环和内容线）', () {
        // 品牌蓝是用户指定的鲜亮主题蓝：浅色下落在白 / 浅灰块上只有 2.1～2.4:1，
        // 作为明确例外记录（03 第 2.1 节）；2 dp 的粗环加上输入框聚焦时的底色变化一起
        // 承担可见度。这里只守一个下限，免得有人把品牌色换得更浅。深色下仍要 ≥ 3:1
        final ringFloor = brightness == Brightness.light ? 2.0 : _graphic;
        expect(
          contrast(scheme.primary, colors.block),
          greaterThanOrEqualTo(ringFloor),
          reason: '品牌蓝焦点环 / 块',
        );
        expect(
          contrast(scheme.primary, colors.inset),
          greaterThanOrEqualTo(ringFloor),
          reason: '品牌蓝焦点环 / 嵌入',
        );
        // 内容线（函数图坐标框、取景框、进度里"跳过"的那一段）画在纸面 / 块上：≥ 3:1
        for (final (name, background) in [
          ('纸面', scheme.surface),
          ('块', colors.block),
        ]) {
          expect(
            contrast(scheme.outline, background),
            greaterThanOrEqualTo(_graphic),
            reason: 'outline（内容线）/ $name',
          );
        }
        // 画布比块深一档（层才分得开，上面的相邻层检查），所以直接画在画布上的状态图形
        // 在浅色下是 2.9:1，作为明确例外记录（03 第 2.7 节）；这里守住下限
        expect(
          contrast(scheme.outline, colors.canvas),
          greaterThanOrEqualTo(2.8),
          reason: 'outline（内容线）/ 画布',
        );
      });

      // 没有线，层要靠底色分得开：相邻两层的明度比 ≥ 1.1:1（03 第 2.7 节）
      test('画布 / 块 / 嵌入：相邻两层分得开', () {
        const layerGap = 1.1;
        expect(
          contrast(colors.canvas, colors.block),
          greaterThanOrEqualTo(layerGap),
          reason: '画布 / 块',
        );
        expect(
          contrast(colors.block, colors.inset),
          greaterThanOrEqualTo(layerGap),
          reason: '块 / 嵌入',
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
