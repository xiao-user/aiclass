import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../tokens.dart';

/// 按钮外观：实心 / 浅底（tonal）/ 描边 / 纯文字。
enum AppButtonKind { filled, tonal, outlined, text }

/// 按钮尺寸：主按钮和并列按钮 56 / 弹窗与工具栏 48 / 紧凑卡片里 40。
/// 40 高的按钮触控区域仍会补足到 48（主题里 `materialTapTargetSize: padded`）。
enum AppButtonSize {
  large(AppSizes.buttonLarge, AppSpacing.xl, AppIconSizes.m),
  medium(AppSizes.buttonMedium, AppSpacing.l, AppIconSizes.s),
  small(AppSizes.buttonSmall, AppSpacing.m, AppIconSizes.s);

  const AppButtonSize(this.height, this.horizontalPadding, this.iconSize);

  final double height;
  final double horizontalPadding;
  final double iconSize;
}

/// 按钮样式的唯一来源：[AppButton] 和 [AppTheme] 里的 Material 按钮主题都从这里取，
/// 所以即使有第三方组件里出现原生按钮，外观也一致。
abstract final class AppButtonStyles {
  static const _shape = RoundedRectangleBorder(borderRadius: AppRadii.control);

  /// 某个 外观 + 语气 组合的（底色, 文字色）。底色为 null 表示透明。
  static (Color?, Color) colorsOf({
    required ColorScheme scheme,
    required AppColors colors,
    required AppButtonKind kind,
    required AppTone tone,
  }) {
    final t = AppToneColors.resolve(tone, scheme, colors);
    return switch (kind) {
      AppButtonKind.filled => (t.solid, t.onSolid ?? t.onContainer),
      AppButtonKind.tonal => (t.container, t.onContainer),
      AppButtonKind.outlined || AppButtonKind.text => (
        null,
        switch (tone) {
          // 品牌蓝直接放在页面底色上作文字，对比度 ≥ 4.5（测试保证）
          AppTone.brand => scheme.primary,
          AppTone.danger => scheme.error,
          _ => t.onContainer,
        },
      ),
    };
  }

  static ButtonStyle resolve({
    required ColorScheme scheme,
    required AppColors colors,
    required TextTheme textTheme,
    required AppButtonKind kind,
    required AppButtonSize size,
    AppTone tone = AppTone.brand,
  }) {
    final (background, foreground) = colorsOf(
      scheme: scheme,
      colors: colors,
      kind: kind,
      tone: tone,
    );
    final disabledForeground = scheme.onSurface.withValues(alpha: 0.38);
    final disabledBackground = scheme.onSurface.withValues(alpha: 0.12);
    final textStyle = size == AppButtonSize.large
        ? textTheme.titleMedium
        : textTheme.labelLarge;
    final padding = EdgeInsets.symmetric(
      horizontal: kind == AppButtonKind.text
          ? AppSpacing.m
          : size.horizontalPadding,
    );
    final minimumSize = Size(AppSizes.buttonMinWidth, size.height);

    switch (kind) {
      case AppButtonKind.filled:
      case AppButtonKind.tonal:
        return FilledButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          disabledBackgroundColor: disabledBackground,
          disabledForegroundColor: disabledForeground,
          minimumSize: minimumSize,
          padding: padding,
          shape: _shape,
          textStyle: textStyle,
          elevation: 0,
          iconSize: size.iconSize,
          splashFactory: InkRipple.splashFactory,
        );
      case AppButtonKind.outlined:
        final color = tone == AppTone.brand || tone == AppTone.neutral
            ? scheme.outline
            : AppToneColors.resolve(tone, scheme, colors).accent;
        return OutlinedButton.styleFrom(
          foregroundColor: foreground,
          disabledForegroundColor: disabledForeground,
          minimumSize: minimumSize,
          padding: padding,
          shape: _shape,
          textStyle: textStyle,
          iconSize: size.iconSize,
          splashFactory: InkRipple.splashFactory,
        ).copyWith(
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.disabled)
                  ? disabledBackground
                  : color,
            ),
          ),
        );
      case AppButtonKind.text:
        return TextButton.styleFrom(
          foregroundColor: foreground,
          disabledForegroundColor: disabledForeground,
          minimumSize: minimumSize,
          padding: padding,
          shape: _shape,
          textStyle: textStyle,
          iconSize: size.iconSize,
          splashFactory: InkRipple.splashFactory,
        );
    }
  }
}

void _noop() {}

/// 统一的按钮。页面里不直接使用 Material 的 FilledButton / OutlinedButton / TextButton。
///
/// - [AppButton.primary]：这一屏最重要的一个动作（一屏只有一个）
/// - [AppButton.secondary]：次要但常用的动作
/// - [AppButton.outline]：与主按钮并列的备选
/// - [AppButton.text]：取消、查看全部等轻量操作
/// - [AppButton.danger]：不可恢复操作的确认（删除、清空）
/// - [AppButton.tonal]：需要语义色的选择（复习自评、提示按钮）
///
/// [label] 和 [child] 二选一：文字用 [label]，需要自定义内容（公式、两行文字）时用 [child]。
/// [loading] 时显示进度圈、保持按钮宽度不跳动、不可再点。
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    this.label,
    this.child,
    required this.onPressed,
    this.icon,
    this.kind = AppButtonKind.filled,
    this.tone = AppTone.brand,
    this.size,
    this.expand = false,
    this.loading = false,
  }) : assert(
         (label != null) != (child != null),
         'label 和 child 必须且只能传一个',
       ),
       assert(
         kind != AppButtonKind.filled ||
             tone == AppTone.brand ||
             tone == AppTone.danger,
         '实心按钮只能是 brand 或 danger；其他语气请用 tonal',
       );

  const AppButton.primary({
    Key? key,
    String? label,
    Widget? child,
    required VoidCallback? onPressed,
    IconData? icon,
    AppButtonSize? size,
    bool expand = false,
    bool loading = false,
  }) : this(
         key: key,
         label: label,
         child: child,
         onPressed: onPressed,
         icon: icon,
         size: size,
         expand: expand,
         loading: loading,
       );

  const AppButton.secondary({
    Key? key,
    String? label,
    Widget? child,
    required VoidCallback? onPressed,
    IconData? icon,
    AppButtonSize? size,
    bool expand = false,
    bool loading = false,
  }) : this(
         key: key,
         label: label,
         child: child,
         onPressed: onPressed,
         icon: icon,
         kind: AppButtonKind.tonal,
         size: size,
         expand: expand,
         loading: loading,
       );

  const AppButton.outline({
    Key? key,
    String? label,
    Widget? child,
    required VoidCallback? onPressed,
    IconData? icon,
    AppButtonSize? size,
    bool expand = false,
    bool loading = false,
  }) : this(
         key: key,
         label: label,
         child: child,
         onPressed: onPressed,
         icon: icon,
         kind: AppButtonKind.outlined,
         size: size,
         expand: expand,
         loading: loading,
       );

  const AppButton.text({
    Key? key,
    String? label,
    Widget? child,
    required VoidCallback? onPressed,
    IconData? icon,
    AppTone tone = AppTone.brand,
    AppButtonSize? size,
    bool expand = false,
    bool loading = false,
  }) : this(
         key: key,
         label: label,
         child: child,
         onPressed: onPressed,
         icon: icon,
         kind: AppButtonKind.text,
         tone: tone,
         size: size,
         expand: expand,
         loading: loading,
       );

  const AppButton.danger({
    Key? key,
    String? label,
    Widget? child,
    required VoidCallback? onPressed,
    IconData? icon,
    AppButtonKind kind = AppButtonKind.filled,
    AppButtonSize? size,
    bool expand = false,
    bool loading = false,
  }) : this(
         key: key,
         label: label,
         child: child,
         onPressed: onPressed,
         icon: icon,
         kind: kind,
         tone: AppTone.danger,
         size: size,
         expand: expand,
         loading: loading,
       );

  const AppButton.tonal({
    Key? key,
    String? label,
    Widget? child,
    required VoidCallback? onPressed,
    required AppTone tone,
    IconData? icon,
    AppButtonSize? size,
    bool expand = false,
    bool loading = false,
  }) : this(
         key: key,
         label: label,
         child: child,
         onPressed: onPressed,
         icon: icon,
         kind: AppButtonKind.tonal,
         tone: tone,
         size: size,
         expand: expand,
         loading: loading,
       );

  final String? label;
  final Widget? child;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonKind kind;
  final AppTone tone;

  /// 默认：文字按钮 48，其余 56。
  final AppButtonSize? size;
  final bool expand;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final size =
        this.size ??
        (kind == AppButtonKind.text
            ? AppButtonSize.medium
            : AppButtonSize.large);
    final style = AppButtonStyles.resolve(
      scheme: scheme,
      colors: context.appColors,
      textTheme: context.textStyles,
      kind: kind,
      tone: tone,
      size: size,
    );
    final (_, foreground) = AppButtonStyles.colorsOf(
      scheme: scheme,
      colors: context.appColors,
      kind: kind,
      tone: tone,
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: size.iconSize),
          const SizedBox(width: AppSpacing.s),
        ],
        Flexible(child: child ?? Text(label!, textAlign: TextAlign.center)),
      ],
    );
    final body = loading
        ? Stack(
            alignment: Alignment.center,
            children: [
              // 文字保留但不可见：按钮宽度不随加载状态跳动
              Opacity(opacity: 0, child: content),
              SizedBox.square(
                dimension: size.iconSize,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: foreground,
                ),
              ),
            ],
          )
        : content;
    // 加载中保持"可点击"的外观（不变灰），只是点了没反应
    final callback = loading ? (onPressed == null ? null : _noop) : onPressed;

    final button = switch (kind) {
      AppButtonKind.filled ||
      AppButtonKind.tonal => FilledButton(
        onPressed: callback,
        style: style,
        child: body,
      ),
      AppButtonKind.outlined => OutlinedButton(
        onPressed: callback,
        style: style,
        child: body,
      ),
      AppButtonKind.text => TextButton(
        onPressed: callback,
        style: style,
        child: body,
      ),
    };
    final guarded = loading ? AbsorbPointer(child: button) : button;
    return expand
        ? SizedBox(width: double.infinity, child: guarded)
        : guarded;
  }
}

/// 图标按钮外观：普通 / 浅底 / 实心 / 深色取景界面上的半透明底。
enum AppIconButtonKind { standard, tonal, filled, overlay }

/// 图标按钮尺寸：48 / 56（图标都是 24，只是触控区域和视觉分量更大）。
enum AppIconButtonSize {
  regular(AppSizes.buttonMedium, AppIconSizes.m),
  large(AppSizes.buttonLarge, AppIconSizes.m);

  const AppIconButtonSize(this.box, this.icon);

  final double box;
  final double icon;
}

/// 统一的图标按钮。[tooltip] 必填：读屏软件靠它朗读，长按也会显示。
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selectedIcon,
    this.selected = false,
    this.kind = AppIconButtonKind.standard,
    this.size = AppIconButtonSize.regular,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// 开关型按钮（橡皮、手电筒）选中时的图标。
  final IconData? selectedIcon;
  final bool selected;
  final AppIconButtonKind kind;
  final AppIconButtonSize size;

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final disabledForeground = scheme.onSurface.withValues(alpha: 0.38);
    final disabledBackground = scheme.onSurface.withValues(alpha: 0.12);
    final box = Size.square(size.box);
    final style = switch (kind) {
      AppIconButtonKind.standard => IconButton.styleFrom(
        minimumSize: box,
        fixedSize: box,
        splashFactory: InkRipple.splashFactory,
      ),
      AppIconButtonKind.tonal => IconButton.styleFrom(
        minimumSize: box,
        fixedSize: box,
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        disabledBackgroundColor: disabledBackground,
        disabledForegroundColor: disabledForeground,
        splashFactory: InkRipple.splashFactory,
      ),
      AppIconButtonKind.filled => IconButton.styleFrom(
        minimumSize: box,
        fixedSize: box,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: disabledBackground,
        disabledForegroundColor: disabledForeground,
        splashFactory: InkRipple.splashFactory,
      ),
      AppIconButtonKind.overlay => IconButton.styleFrom(
        minimumSize: box,
        fixedSize: box,
        backgroundColor: AppCameraColors.overlay,
        foregroundColor: AppCameraColors.onBackground,
        disabledBackgroundColor: AppCameraColors.overlay,
        disabledForegroundColor: AppCameraColors.onBackgroundMuted,
        splashFactory: InkRipple.splashFactory,
      ),
    };
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      isSelected: selectedIcon == null ? null : selected,
      icon: Icon(icon),
      selectedIcon: selectedIcon == null ? null : Icon(selectedIcon),
      iconSize: size.icon,
      style: style,
    );
  }
}
