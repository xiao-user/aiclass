import 'package:flutter/painting.dart';

import 'app_colors.dart';
import 'app_theme.dart';

/// 把 App 的两套主题映射为互动网页的 CSS 变量，避免重复维护色值。
abstract final class AppWebTheme {
  static String apply(String template) {
    var html = template;
    for (final dark in [false, true]) {
      final theme = dark ? AppTheme.dark() : AppTheme.light();
      final scheme = theme.colorScheme;
      final colors = theme.extension<AppColors>()!;
      final prefix = dark ? 'DARK' : 'LIGHT';
      final palette = <String, Color>{
        'INK': scheme.onSurface,
        'FILL': scheme.primaryContainer,
        'ACCENT': colors.onCorrectiveContainer,
        'BUTTON': colors.brandFill,
        'EDGE': colors.brandEdge,
        'ON_BUTTON': colors.onBrandFill,
      };
      for (final entry in palette.entries) {
        final hex = (entry.value.toARGB32() & 0xFFFFFF)
            .toRadixString(16)
            .padLeft(6, '0');
        html = html.replaceAll('{{${prefix}_${entry.key}}}', '#$hex');
      }
    }
    return html;
  }
}
