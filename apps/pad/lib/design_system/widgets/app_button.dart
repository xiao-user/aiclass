import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../feedback/app_feedback.dart';
import '../motion/press_depth.dart';
import '../tokens.dart';

/// 按钮外观：实心 / 浅底（tonal）/ 描边 / 纯文字。
enum AppButtonKind { filled, tonal, outlined, text }

/// 按钮尺寸：主按钮和并列按钮 56 / 弹窗与工具栏 48 / 紧凑卡片里 40。
/// 40 高的按钮触控区域仍会补足到 48（见 [AppTouchTarget]）。
enum AppButtonSize {
  large(AppSizes.buttonLarge, AppSpacing.xl, AppIconSizes.m),
  medium(AppSizes.buttonMedium, AppSpacing.l, AppIconSizes.s),
  small(AppSizes.buttonSmall, AppSpacing.m, AppIconSizes.s);

  const AppButtonSize(this.height, this.horizontalPadding, this.iconSize);

  final double height;
  final double horizontalPadding;
  final double iconSize;
}

typedef _Decoration =
    FVariants<
      FTappableVariantConstraint,
      FTappableVariant,
      Decoration,
      DecorationDelta
    >;

typedef _Text =
    FVariants<
      FTappableVariantConstraint,
      FTappableVariant,
      TextStyle,
      TextStyleDelta
    >;

typedef _Icon =
    FVariants<
      FTappableVariantConstraint,
      FTappableVariant,
      IconThemeData,
      IconThemeDataDelta
    >;

typedef _Progress =
    FVariants<
      FTappableVariantConstraint,
      FTappableVariant,
      FCircularProgressStyle,
      FCircularProgressStyleDelta
    >;

/// 按钮样式的唯一来源：[AppButton]、[AppIconButton] 和 forui 主题里的按钮样式都从这里取，
/// 所以即使有第三方组件里出现 forui 的按钮，外观也一致。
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

  /// 禁用态：文字 38%、底色 12%（与 Material 一致），描边按钮的描边也退到 12%。
  static Color disabledForeground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.38);

  static Color disabledBackground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// 一个 外观 + 语气 + 尺寸 的完整 forui 按钮样式。
  static FButtonStyle of(
    BuildContext context, {
    required AppButtonKind kind,
    required AppButtonSize size,
    AppTone tone = AppTone.brand,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    return resolve(
      forui: context.theme,
      scheme: scheme,
      colors: theme.extension<AppColors>()!,
      textStyle: size == AppButtonSize.large
          ? textTheme.titleMedium!
          : textTheme.labelLarge!,
      kind: kind,
      tone: tone,
      constraints: BoxConstraints(
        minWidth: AppSizes.buttonMinWidth,
        minHeight: size.height,
      ),
      // 上下的空白只在文字换成好几行、撑高按钮时才看得出来；一行时按钮高度由最小高度决定
      padding: EdgeInsets.symmetric(
        horizontal: kind == AppButtonKind.text
            ? AppSpacing.m
            : size.horizontalPadding,
        vertical: AppSpacing.xs,
      ),
      iconSize: size.iconSize,
    );
  }

  /// 不依赖 `BuildContext` 的版本：主题（`AppForuiTheme`）里的按钮样式也用它。
  static FButtonStyle resolve({
    required FThemeData forui,
    required ColorScheme scheme,
    required AppColors colors,
    required TextStyle textStyle,
    required AppButtonKind kind,
    required AppTone tone,
    required BoxConstraints constraints,
    required EdgeInsetsGeometry padding,
    required double iconSize,
    ShapeBorder shape = _shape,
    EdgeInsetsGeometry? iconPadding,
    List<BoxShadow>? shadows,
  }) {
    final (background, foreground) = colorsOf(
      scheme: scheme,
      colors: colors,
      kind: kind,
      tone: tone,
    );
    final toneColors = AppToneColors.resolve(tone, scheme, colors);
    final fColors = forui.colors;
    final disabledFg = disabledForeground(scheme);
    final disabledBg = disabledBackground(scheme);

    // 按下 / 悬停时的底色：实心和浅底沿用 forui 的"明暗微调"，描边和文字用一层极浅的中性底
    final Color pressed = switch (kind) {
      AppButtonKind.filled || AppButtonKind.tonal => fColors.hover(background!),
      AppButtonKind.outlined => scheme.surfaceContainer,
      AppButtonKind.text => foreground.withValues(alpha: 0.08),
    };

    final BorderSide side = kind == AppButtonKind.outlined
        ? BorderSide(
            color: tone == AppTone.brand || tone == AppTone.neutral
                ? scheme.outline
                : toneColors.accent,
          )
        : BorderSide.none;
    final ShapeBorder idleShape = shape is RoundedRectangleBorder
        ? RoundedRectangleBorder(borderRadius: shape.borderRadius, side: side)
        : shape;
    final ShapeBorder disabledShape = shape is RoundedRectangleBorder
        ? RoundedRectangleBorder(
            borderRadius: shape.borderRadius,
            side: kind == AppButtonKind.outlined
                ? BorderSide(color: disabledBg)
                : BorderSide.none,
          )
        : shape;

    final decoration = _Decoration.from(
      ShapeDecoration(color: background, shape: idleShape, shadows: shadows),
      variants: {
        [FTappableVariant.hovered, FTappableVariant.pressed]:
            DecorationDelta.shapeDelta(color: pressed),
        [FTappableVariant.disabled]: DecorationDelta.shapeDelta(
          color: switch (kind) {
            AppButtonKind.filled || AppButtonKind.tonal => disabledBg,
            _ => null,
          },
          shape: disabledShape,
        ),
      },
    );

    final text = _Text.from(
      textStyle.copyWith(
        color: foreground,
        // 行高交给容器的最小高度和垂直居中，不让字体的行高影响按钮高度
        height: 1,
        leadingDistribution: TextLeadingDistribution.even,
      ),
      variants: {
        [FTappableVariant.disabled]: TextStyleDelta.delta(color: disabledFg),
      },
    );
    final icon = _Icon.from(
      IconThemeData(color: foreground, size: iconSize),
      variants: {
        [FTappableVariant.disabled]: IconThemeDataDelta.delta(
          color: disabledFg,
        ),
      },
    );
    final progress = _Progress.from(
      FCircularProgressStyle(
        iconStyle: IconThemeData(color: foreground, size: iconSize),
      ),
      variants: {
        [FTappableVariant.disabled]: FCircularProgressStyleDelta.delta(
          iconStyle: IconThemeDataDelta.delta(color: disabledFg),
        ),
      },
    );

    return FButtonStyle(
      decoration: decoration,
      contentStyle: FButtonContentStyle(
        textStyle: text,
        iconStyle: icon,
        circularProgressStyle: progress,
        constraints: constraints,
        padding: padding,
        spacing: AppSpacing.s,
      ),
      iconContentStyle: FButtonIconContentStyle(
        iconStyle: icon,
        constraints: BoxConstraints(
          minWidth: constraints.minHeight,
          minHeight: constraints.minHeight,
        ),
        padding: iconPadding ?? EdgeInsets.zero,
      ),
      tappableStyle: forui.style.tappableStyle,
      focusedOutlineStyle: FFocusedOutlineStyle(
        color: scheme.primary,
        borderRadius: shape is RoundedRectangleBorder
            ? shape.borderRadius
            : AppRadii.control,
      ),
    );
  }
}

/// 视觉上小于 48 dp 的可点元素，触控区域补足到 [AppSizes.minTouchTarget]（02 第 4.1 节）。
///
/// 外面补的这一圈也能点；点在里面的按钮上时，仍由按钮自己响应（手势竞技场里最里层的赢）。
class AppTouchTarget extends StatelessWidget {
  const AppTouchTarget({
    super.key,
    required this.visualHeight,
    required this.onTap,
    required this.child,
  });

  final double visualHeight;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (visualHeight >= AppSizes.minTouchTarget) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: onTap,
      excludeFromSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.minTouchTarget),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      ),
    );
  }
}

void _noop() {}

/// 统一的按钮。页面里不直接使用 forui 或 Material 的按钮。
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
  }) : assert((label != null) != (child != null), 'label 和 child 必须且只能传一个'),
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
    final size =
        this.size ??
        (kind == AppButtonKind.text
            ? AppButtonSize.medium
            : AppButtonSize.large);
    final style = AppButtonStyles.of(
      context,
      kind: kind,
      tone: tone,
      size: size,
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon), const SizedBox(width: AppSpacing.s)],
        Flexible(child: child ?? Text(label!, textAlign: TextAlign.center)),
      ],
    );
    final body = loading
        ? Stack(
            alignment: Alignment.center,
            children: [
              // 文字保留但不可见：按钮宽度不随加载状态跳动
              Opacity(opacity: 0, child: content),
              const FCircularProgress(),
            ],
          )
        : content;
    // 加载中保持"可点击"的外观（不变灰），只是点了没反应
    final solid = kind == AppButtonKind.filled;
    final VoidCallback? press = onPressed == null
        ? null
        : solid
        ? () {
            // 实心主按钮有一声轻响和一下轻触
            context.feedback.fire(FeedbackEvent.press);
            onPressed!();
          }
        : onPressed;
    final callback = loading ? (onPressed == null ? null : _noop) : press;

    final button = FButton(
      style: style,
      onPress: callback,
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      // forui 把内容放在一个 Row 里、不给它约束，文字永远排成一行（真题的选项常常是整句话，
      // 会冲出按钮）。用 Flexible 包住：有宽度上限时文字换行，没有上限（横向滚动里）时和以前一样
      builder: (context, style, textStyle, iconStyle, progressStyle, child) =>
          Flexible(child: child!),
      child: body,
    );
    final guarded = loading ? AbsorbPointer(child: button) : button;
    final padded = AppTouchTarget(
      visualHeight: size.height,
      onTap: loading ? null : onPressed,
      child: guarded,
    );
    // 实心和浅底按钮有"底边"，按下时下沉、松手弹回（有分量的按压）
    final (background, _) = AppButtonStyles.colorsOf(
      scheme: Theme.of(context).colorScheme,
      colors: Theme.of(context).extension<AppColors>()!,
      kind: kind,
      tone: tone,
    );
    final chunky = kind == AppButtonKind.filled || kind == AppButtonKind.tonal;
    final pressable = chunky && background != null
        ? PressDepth(
            enabled: onPressed != null,
            edgeColor: edgeOf(background),
            child: padded,
          )
        : padded;
    return expand
        ? SizedBox(width: double.infinity, child: pressable)
        : pressable;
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

/// 统一的图标按钮。[tooltip] 必填：读屏软件靠它朗读，长按 / 悬停也会显示。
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fColors = context.theme.colors;
    final disabledFg = AppButtonStyles.disabledForeground(scheme);
    final disabledBg = AppButtonStyles.disabledBackground(scheme);

    // (底色, 图标色, 禁用底色, 禁用图标色)
    final (Color?, Color, Color?, Color) palette = switch (kind) {
      AppIconButtonKind.standard => (
        null,
        scheme.onSurfaceVariant,
        null,
        disabledFg,
      ),
      AppIconButtonKind.tonal => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        disabledBg,
        disabledFg,
      ),
      AppIconButtonKind.filled => (
        scheme.primary,
        scheme.onPrimary,
        disabledBg,
        disabledFg,
      ),
      AppIconButtonKind.overlay => (
        AppCameraColors.overlay,
        AppCameraColors.onBackground,
        AppCameraColors.overlay,
        AppCameraColors.onBackgroundMuted,
      ),
    };
    final (
      background,
      foreground,
      disabledBackgroundColor,
      disabledForeground,
    ) = palette;
    final pressed = background == null
        ? foreground.withValues(alpha: 0.12)
        : fColors.hover(background);

    final iconStyle = _Icon.from(
      IconThemeData(color: foreground, size: size.icon),
      variants: {
        [FTappableVariant.disabled]: IconThemeDataDelta.delta(
          color: disabledForeground,
        ),
      },
    );
    final style = FButtonStyle(
      decoration: _Decoration.from(
        ShapeDecoration(color: background, shape: const CircleBorder()),
        variants: {
          [FTappableVariant.hovered, FTappableVariant.pressed]:
              DecorationDelta.shapeDelta(color: pressed),
          [FTappableVariant.disabled]: DecorationDelta.shapeDelta(
            color: disabledBackgroundColor,
          ),
        },
      ),
      contentStyle: FButtonContentStyle(
        textStyle: const _Text.all(TextStyle()),
        iconStyle: iconStyle,
        circularProgressStyle: _Progress.all(
          FCircularProgressStyle(
            iconStyle: IconThemeData(color: foreground, size: size.icon),
          ),
        ),
      ),
      iconContentStyle: FButtonIconContentStyle(
        iconStyle: iconStyle,
        constraints: BoxConstraints.tightFor(width: size.box, height: size.box),
        padding: EdgeInsets.all((size.box - size.icon) / 2),
      ),
      tappableStyle: context.theme.style.tappableStyle,
      focusedOutlineStyle: FFocusedOutlineStyle(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(size.box),
      ),
    );

    final shown = selected && selectedIcon != null ? selectedIcon! : icon;
    return FTooltip(
      tipBuilder: (context, _) => Text(tooltip),
      child: FButton.icon(
        style: style,
        onPress: onPressed,
        semanticsLabel: tooltip,
        semanticsTooltip: tooltip,
        child: Icon(shown),
      ),
    );
  }
}
