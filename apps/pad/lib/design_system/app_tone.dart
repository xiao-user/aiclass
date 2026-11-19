import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'tokens/icons.dart';
import 'tokens/palette.dart';

enum AppTone {
  neutral,

  brand,

  success,

  confident,

  hint,

  corrective,

  summary,

  danger,
}

extension AppToneIcon on AppTone {
  IconData get icon => switch (this) {
    AppTone.neutral || AppTone.brand => AppIcons.info,
    AppTone.success => AppIcons.success,
    AppTone.confident => AppIcons.verified,
    AppTone.hint => AppIcons.hint,
    AppTone.corrective => AppIcons.corrective,
    AppTone.summary => AppIcons.bookmark,
    AppTone.danger => AppIcons.alert,
  };
}

@immutable
class AppToneColors {
  const AppToneColors({
    required this.container,
    required this.subtle,
    required this.onContainer,
    required this.accent,
    this.solid,
    this.onSolid,
    required this.marker,
    required this.onMarker,
    this.edge,
  });

  final Color container;

  final Color subtle;

  final Color onContainer;

  final Color accent;

  final Color marker;
  final Color onMarker;

  final Color? edge;

  final Color? solid;
  final Color? onSolid;

  static AppToneColors resolve(
    AppTone tone,
    ColorScheme scheme,
    AppColors colors,
  ) {
    return switch (tone) {
      AppTone.neutral => AppToneColors(
        container: colors.inset,
        subtle: colors.inset,
        onContainer: scheme.onSurface,
        accent: scheme.onSurfaceVariant,
        marker: scheme.surfaceContainerHighest,
        onMarker: scheme.onSurface,
      ),
      AppTone.brand => AppToneColors(
        container: scheme.primaryContainer,
        subtle: colors.brandSubtle,
        onContainer: scheme.onPrimaryContainer,
        accent: colors.brandFill,
        solid: colors.brandFill,
        onSolid: colors.onBrandFill,
        marker: colors.brandFill,
        onMarker: AppPalette.onBrandMarker,
        edge: colors.brandEdge,
      ),
      AppTone.success => AppToneColors(
        container: colors.successContainer,
        subtle: colors.successSubtle,
        onContainer: colors.onSuccessContainer,
        accent: colors.onSuccessContainer,
        marker: colors.success,
        onMarker: AppPalette.onSuccessMarker,
      ),
      AppTone.confident => AppToneColors(
        container: colors.confidentContainer,
        subtle: colors.confidentSubtle,
        onContainer: colors.onConfidentContainer,
        accent: colors.onConfidentContainer,
        marker: colors.confident,
        onMarker: AppPalette.onConfidentMarker,
      ),
      AppTone.hint => AppToneColors(
        container: colors.hintContainer,
        subtle: colors.hintSubtle,
        onContainer: colors.onHintContainer,
        accent: colors.onHintContainer,
        marker: colors.hint,
        onMarker: AppPalette.onHintMarker,
      ),
      AppTone.corrective => AppToneColors(
        container: colors.correctiveContainer,
        subtle: colors.correctiveSubtle,
        onContainer: colors.onCorrectiveContainer,
        accent: colors.onCorrectiveContainer,
        marker: colors.corrective,
        onMarker: AppPalette.onCorrectiveMarker,
      ),
      AppTone.summary => AppToneColors(
        container: colors.summaryContainer,
        subtle: colors.summarySubtle,
        onContainer: colors.onSummaryContainer,
        accent: colors.onSummaryContainer,
        marker: colors.summary,
        onMarker: AppPalette.onSummaryMarker,
      ),
      AppTone.danger => AppToneColors(
        container: scheme.errorContainer,
        subtle: scheme.errorContainer,
        onContainer: scheme.onErrorContainer,
        accent: scheme.error,
        solid: scheme.error,
        onSolid: scheme.onError,
        marker: scheme.error,
        onMarker: scheme.onError,
      ),
    };
  }
}

extension AppToneContext on BuildContext {
  AppToneColors tone(AppTone tone) => AppToneColors.resolve(
    tone,
    Theme.of(this).colorScheme,
    Theme.of(this).extension<AppColors>()!,
  );
}
