import 'dart:io';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('全部页面与公共组件不再维护另一份字面量色板', () {
    const allowed = {
      // Generated, provenance-checked source of the eight approved families.
      'lib/design_system/tokens/radix_colors.dart',
      // Black, white and transparent technical primitives only.
      'lib/design_system/tokens/palette.dart',
      // User-requested original loading artwork pigment (book, pages, glow, mist).
      'lib/design_system/tokens/thinking_palette.dart',
      // User-supplied Figma detail screen; scoped artwork palette, not a theme.
      'lib/design_system/tokens/mistake_detail_palette.dart',
      // A simulated photograph: desk, paper, printed text and shadows.
      'lib/features/capture/data/sample_photo_factory.dart',
    };
    final rawColor = RegExp(
      r'\bColor\(\s*(?:0x|\d)|\bColor\.from(?:ARGB|RGBO|RGBO32)\(|\bColors\.[a-zA-Z]+|\bHSLColor\.',
    );
    final directPalette = RegExp(r'\bAppRadix(?:Colors|Light|Dark)\b');
    final violations = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      if (!allowed.contains(file.path) && rawColor.hasMatch(source)) {
        violations.add('${file.path}: 请从设计系统的语义颜色入口取色');
      }
      if (!file.path.startsWith('lib/design_system/') &&
          directPalette.hasMatch(source)) {
        violations.add('${file.path}: 页面不能直接挑选 Radix 刻度');
      }
    }
    expect(violations, isEmpty);
    final primitives = File('lib/design_system/tokens/palette.dart')
        .readAsStringSync();
    expect(
      RegExp(r'\bColor\((0x[\da-fA-F]+)\)')
          .allMatches(primitives)
          .map((m) => m.group(1))
          .toSet(),
      {'0xFF000000', '0xFFFFFFFF', '0x00000000'},
    );
    expect(
      File('lib/design_system/app_theme.dart').readAsStringSync(),
      isNot(contains('ColorScheme.fromSeed')),
    );
  });

  for (final brightness in Brightness.values) {
    final theme = brightness == Brightness.light
        ? AppTheme.light()
        : AppTheme.dark();
    final palette = AppRadixColors.forBrightness(brightness);
    final colors = theme.extension<AppColors>()!;
    final scheme = theme.colorScheme;
    test('全部 Material 颜色角色来自允许的色板（${brightness.name}）', () {
      final approved = <Color>{
        AppPalette.black,
        AppPalette.paperWhite,
        AppPalette.transparent,
        colors.scrim,
      };
      for (final p in [AppRadixColors.light, AppRadixColors.dark]) {
        for (final scale in [
          p.gray,
          p.red,
          p.purple,
          p.blue,
          p.green,
          p.orange,
          p.amber,
          p.mint,
        ]) {
          approved.addAll(scale.values);
        }
      }
      final roles = [
        scheme.primary,
        scheme.onPrimary,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        scheme.primaryFixed,
        scheme.primaryFixedDim,
        scheme.onPrimaryFixed,
        scheme.onPrimaryFixedVariant,
        scheme.secondary,
        scheme.onSecondary,
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.secondaryFixed,
        scheme.secondaryFixedDim,
        scheme.onSecondaryFixed,
        scheme.onSecondaryFixedVariant,
        scheme.tertiary,
        scheme.onTertiary,
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
        scheme.tertiaryFixed,
        scheme.tertiaryFixedDim,
        scheme.onTertiaryFixed,
        scheme.onTertiaryFixedVariant,
        scheme.error,
        scheme.onError,
        scheme.errorContainer,
        scheme.onErrorContainer,
        scheme.surface,
        scheme.onSurface,
        scheme.surfaceDim,
        scheme.surfaceBright,
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
        scheme.outline,
        scheme.outlineVariant,
        scheme.shadow,
        scheme.scrim,
        scheme.inverseSurface,
        scheme.onInverseSurface,
        scheme.inversePrimary,
        scheme.surfaceTint,
      ];
      expect(roles.where((color) => !approved.contains(color)), isEmpty);
      expect(scheme.onSurface, palette.gray.step12);
      expect(scheme.onSurfaceVariant, palette.gray.step11);
    });

    test('三层底色取自 Radix 灰阶：画布 / 块 / 嵌入（${brightness.name}）', () {
      final light = brightness == Brightness.light;
      expect(colors.canvas, light ? palette.gray.step3 : palette.gray.step1);
      expect(colors.block, light ? AppPalette.paperWhite : palette.gray.step3);
      expect(colors.inset, light ? palette.gray.step3 : palette.gray.step4);
    });

    test('淡底取自 Radix 2 阶，比同语气的底色（3 阶）再淡一档（${brightness.name}）', () {
      expect(colors.brandSubtle, palette.blue.step2);
      expect(colors.confidentSubtle, palette.mint.step2);
      expect(colors.successSubtle, palette.green.step2);
      expect(colors.hintSubtle, palette.amber.step2);
      expect(colors.correctiveSubtle, palette.red.step2);
      expect(colors.summarySubtle, palette.purple.step2);
      // 底色（container）还是 3 阶，没有被一并换淡
      expect(colors.successContainer, palette.green.step3);
      expect(colors.hintContainer, palette.amber.step3);
      expect(colors.correctiveContainer, palette.red.step3);
      expect(colors.summaryContainer, palette.purple.step3);
      expect(colors.confidentContainer, palette.mint.step3);
      expect(scheme.primaryContainer, palette.blue.step3);
      for (final tone in AppTone.values) {
        final t = AppToneColors.resolve(tone, scheme, colors);
        if (tone == AppTone.neutral || tone == AppTone.danger) {
          // 中性的底已经是三层底色里的嵌入层、danger 是不可恢复操作：没有更淡的一档
          expect(t.subtle, t.container, reason: '$tone');
        } else {
          expect(t.subtle, isNot(t.container), reason: '$tone');
        }
      }
    });

    test('列表与图谱的六种学情使用相同标记色（${brightness.name}）', () {
      for (final status in KpStatus.values) {
        final tone = AppToneColors.resolve(status.tone, scheme, colors);
        if (status == KpStatus.notStarted) {
          expect(status.tone, AppTone.neutral);
          expect(status.hue, HubHue.gray);
        } else {
          expect(tone.marker, status.hue.fill, reason: status.name);
        }
      }
      expect(KpStatus.solid.tone, isNot(KpStatus.mastered.tone));
      expect(KpStatus.solid.hue, isNot(KpStatus.mastered.hue));
    });

    test('危险实心按钮遵守当前主题的前景，品牌白字保持指定规则（${brightness.name}）', () {
      final (dangerFill, dangerText) = AppButtonStyles.colorsOf(
        scheme: scheme,
        colors: colors,
        kind: AppButtonKind.filled,
        tone: AppTone.danger,
      );
      expect((dangerFill, dangerText), (scheme.error, scheme.onError));
      final (brandFill, brandText) = AppButtonStyles.colorsOf(
        scheme: scheme,
        colors: colors,
        kind: AppButtonKind.filled,
        tone: AppTone.brand,
      );
      expect((brandFill, brandText), (AppPalette.brand, AppPalette.paperWhite));
    });
  }

  test('主题复制与插值保留三层底色', () {
    final light = AppColors.light;
    final dark = AppColors.dark;
    final copied = light.copyWith(
      canvas: dark.canvas,
      block: dark.block,
      inset: dark.inset,
    );
    expect(
      (copied.canvas, copied.block, copied.inset),
      (dark.canvas, dark.block, dark.inset),
    );
    expect(copied.paper, light.paper);
    final mixed = light.lerp(dark, 0.5);
    expect(mixed.canvas, Color.lerp(light.canvas, dark.canvas, 0.5));
    expect(mixed.block, Color.lerp(light.block, dark.block, 0.5));
    expect(mixed.inset, Color.lerp(light.inset, dark.inset, 0.5));
  });

  test('主题复制与插值保留淡底', () {
    final light = AppColors.light;
    final dark = AppColors.dark;
    final copied = light.copyWith(
      brandSubtle: dark.brandSubtle,
      confidentSubtle: dark.confidentSubtle,
      successSubtle: dark.successSubtle,
      hintSubtle: dark.hintSubtle,
      correctiveSubtle: dark.correctiveSubtle,
      summarySubtle: dark.summarySubtle,
    );
    expect(copied.brandSubtle, dark.brandSubtle);
    expect(copied.confidentSubtle, dark.confidentSubtle);
    expect(copied.successSubtle, dark.successSubtle);
    expect(copied.hintSubtle, dark.hintSubtle);
    expect(copied.correctiveSubtle, dark.correctiveSubtle);
    expect(copied.summarySubtle, dark.summarySubtle);
    // 没改的字段原样保留（包括各语气的底色）
    expect(copied.hintContainer, light.hintContainer);
    expect(light.copyWith().hintSubtle, light.hintSubtle);
    for (final t in [0.0, 0.5, 1.0]) {
      final mixed = light.lerp(dark, t);
      expect(
        mixed.brandSubtle,
        Color.lerp(light.brandSubtle, dark.brandSubtle, t),
      );
      expect(
        mixed.confidentSubtle,
        Color.lerp(light.confidentSubtle, dark.confidentSubtle, t),
      );
      expect(
        mixed.successSubtle,
        Color.lerp(light.successSubtle, dark.successSubtle, t),
      );
      expect(
        mixed.hintSubtle,
        Color.lerp(light.hintSubtle, dark.hintSubtle, t),
      );
      expect(
        mixed.correctiveSubtle,
        Color.lerp(light.correctiveSubtle, dark.correctiveSubtle, t),
      );
      expect(
        mixed.summarySubtle,
        Color.lerp(light.summarySubtle, dark.summarySubtle, t),
      );
    }
  });

  test('主题复制与插值保留新增的有把握语义角色', () {
    final light = AppColors.light;
    final dark = AppColors.dark;
    final copied = light.copyWith(
      confident: dark.confident,
      confidentContainer: dark.confidentContainer,
      onConfidentContainer: dark.onConfidentContainer,
    );
    expect(copied.confidentContainer, dark.confidentContainer);
    expect(copied.onConfidentContainer, dark.onConfidentContainer);
    expect(copied.confident, dark.confident);
    expect(copied.paper, light.paper);
    for (final t in [0.0, 0.5, 1.0]) {
      final mixed = light.lerp(dark, t);
      expect(mixed.confident, Color.lerp(light.confident, dark.confident, t));
      expect(
        mixed.confidentContainer,
        Color.lerp(light.confidentContainer, dark.confidentContainer, t),
      );
      expect(
        mixed.onConfidentContainer,
        Color.lerp(light.onConfidentContainer, dark.onConfidentContainer, t),
      );
    }
  });
}
