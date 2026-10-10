import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 列表里的一行：左图标、标题、说明、右侧内容，可点击；最小高度 [AppSizes.buttonLarge]。
///
/// 一组行放在 `AppCard(padding: EdgeInsets.symmetric(vertical: AppSpacing.xs), child: Column(…))` 里，
/// 行与行之间用 [AppDivider] 分隔。
///
/// 行放在已经有内边距的卡片里时用 [flush]：行自己不留左右边距，文字和卡片里其他内容对齐。
/// 没传 [onTap] 的行只是展示，不响应点击。
///
/// 这里没有用 forui 的 `FItem`：它的内容布局不接受"最小高度"约束（会触发布局断言），
/// 而行高 56 是触控尺寸的要求。点击、焦点、读屏仍然用 forui 的 `FTappable`。
class AppListTile extends StatelessWidget {
  const AppListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.selected = false,
    this.flush = false,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool selected;
  final bool flush;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final text = context.textStyles;
    final muted = scheme.onSurfaceVariant;

    final row = Row(
      children: [
        if (leading != null) ...[
          IconTheme.merge(
            data: IconThemeData(color: muted, size: AppIconSizes.m),
            child: leading!,
          ),
          const SizedBox(width: AppSpacing.l),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DefaultTextStyle.merge(
                style: text.bodyLarge?.copyWith(color: scheme.onSurface),
                child: title,
              ),
              if (subtitle != null)
                DefaultTextStyle.merge(
                  style: text.bodyMedium?.copyWith(color: muted),
                  child: subtitle!,
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.m),
          IconTheme.merge(
            data: IconThemeData(color: muted, size: AppIconSizes.m),
            child: DefaultTextStyle.merge(
              style: text.bodyMedium?.copyWith(color: muted),
              child: trailing!,
            ),
          ),
        ],
      ],
    );

    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.buttonLarge),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: flush ? 0 : AppSpacing.l,
          vertical: AppSpacing.s,
        ),
        child: row,
      ),
    );

    ShapeDecoration fill(Color? color) => ShapeDecoration(
      color: color,
      shape: const RoundedRectangleBorder(borderRadius: AppRadii.control),
    );

    if (onTap == null) {
      return DecoratedBox(
        decoration: fill(selected ? scheme.primaryContainer : null),
        child: content,
      );
    }
    return FTappable.static(
      selected: selected,
      onPress: onTap,
      builder: (context, variants, child) => DecoratedBox(
        decoration: fill(
          selected
              ? scheme.primaryContainer
              : variants.contains(FTappableVariant.pressed)
              ? scheme.surfaceContainer
              : null,
        ),
        child: child,
      ),
      child: content,
    );
  }
}

/// 带开关的一行：整行可点，点哪里都切换。
class AppSwitchTile extends StatelessWidget {
  const AppSwitchTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.leading,
    this.flush = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;

  /// 标题前面的图标（可选）。
  final Widget? leading;
  final bool flush;

  @override
  Widget build(BuildContext context) {
    return AppListTile(
      flush: flush,
      leading: leading,
      title: title,
      subtitle: subtitle,
      trailing: IgnorePointer(
        child: FSwitch(
          value: value,
          onChange: onChanged,
          enabled: onChanged != null,
        ),
      ),
      onTap: onChanged == null ? null : () => onChanged!(!value),
    );
  }
}

/// 带复选框的一行（同意条款等）：整行可点，复选框在左边。
class AppCheckboxTile extends StatelessWidget {
  const AppCheckboxTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
        child: FCheckbox(
          value: value,
          onChange: onChanged,
          enabled: onChanged != null,
          label: title,
          description: subtitle,
        ),
      ),
    );
  }
}

/// 行与行之间的细分隔线（也用于侧边栏与内容之间的竖线）。
class AppDivider extends StatelessWidget {
  const AppDivider({super.key, this.vertical = false});

  final bool vertical;

  @override
  Widget build(BuildContext context) =>
      FDivider(axis: vertical ? Axis.vertical : Axis.horizontal);
}
