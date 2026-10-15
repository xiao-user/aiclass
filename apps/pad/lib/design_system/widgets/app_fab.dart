import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../forui/forui_overlays.dart';
import '../tokens.dart';
import 'app_button.dart';

/// 悬浮操作按钮：品牌蓝实心、大圆角、有一层轻阴影（悬浮元素 elevation 2～3）。
///
/// - [AppFab.extended]：图标 + 文字，高 56
/// - [AppFab.large]：只有图标的方块，[AppSizes.fabLarge] 见方
/// - [AppFab.small]：只有图标的方块，[AppSizes.minTouchTarget] 见方（"回到最新"这类附属操作）
/// - [AppFab.quiet]：图标 + 文字，高 56，**浅品牌底 + 品牌色字**，默认带轻阴影（草稿纸入口关闭）。随时可以点开、
///   但不是这一屏要做的事（草稿纸）：不抢主按钮；和其他悬浮按钮一样不出声、没有触感
class AppFab extends StatelessWidget {
  const AppFab.extended({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.elevated = true,
  }) : tooltip = null,
       _kind = _FabKind.extended,
       _quiet = false;

  const AppFab.quiet({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.elevated = true,
  }) : tooltip = null,
       _kind = _FabKind.extended,
       _quiet = true;

  const AppFab.large({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.elevated = false,
  }) : label = null,
       _kind = _FabKind.large,
       _quiet = false;

  const AppFab.small({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.elevated = true,
  }) : label = null,
       _kind = _FabKind.small,
       _quiet = false;

  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback onPressed;
  final _FabKind _kind;
  final bool _quiet;

  /// 是否带阴影。侧边栏里的按钮贴着导航栏，不需要。
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final style = AppButtonStyles.resolve(
      forui: context.theme,
      scheme: scheme,
      colors: theme.extension<AppColors>()!,
      textStyle: theme.textTheme.titleMedium!,
      kind: _quiet ? AppButtonKind.tonal : AppButtonKind.filled,
      tone: AppTone.brand,
      constraints: switch (_kind) {
        _FabKind.large => const BoxConstraints.tightFor(
          width: AppSizes.fabLarge,
          height: AppSizes.fabLarge,
        ),
        _FabKind.small => const BoxConstraints.tightFor(
          width: AppSizes.minTouchTarget,
          height: AppSizes.minTouchTarget,
        ),
        _FabKind.extended => const BoxConstraints(
          minWidth: AppSizes.buttonLarge,
          minHeight: AppSizes.buttonLarge,
        ),
      },
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
      iconSize: _kind == _FabKind.large ? AppIconSizes.l : AppIconSizes.m,
      iconPadding: EdgeInsets.zero,
      shape: _kind == _FabKind.small ? AppShapes.control : AppShapes.card,
      shadows: elevated ? AppForuiOverlays.shadow(scheme) : null,
    );
    if (_kind != _FabKind.extended) {
      return FButton.icon(
        style: style,
        semanticsLabel: tooltip,
        semanticsTooltip: tooltip,
        onPress: onPressed,
        child: Icon(icon),
      );
    }
    return FButton(
      style: style,
      mainAxisSize: MainAxisSize.min,
      onPress: onPressed,
      prefix: Icon(icon),
      child: Text(label!),
    );
  }
}

enum _FabKind { extended, large, small }
