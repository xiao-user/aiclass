import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../widgets/app_button.dart';
import 'surface_scope.dart';

/// 页面骨架：顶栏（返回、标题、操作）+ 内容 + 底部栏。页面里不直接用 `Scaffold` / `AppBar`。
///
/// 默认的底是画布 `AppColors.canvas`，也是 [AppSurfaceScope] 的起点：
/// 放在上面的卡片是块层，块里的输入框、筛选块是嵌入层（03 第 2.7 节）。
///
/// - [title]：标题（一行，放不下时省略），左对齐，字号 `titleLarge`
/// - [leading]：左侧按钮；不传时，页面能返回就自动放一个返回按钮（[automaticallyImplyLeading]）
/// - [actions]：右侧操作，从左到右排列
/// - [bottom]：顶栏下面的一条内容（例如复习进度条）
/// - [bottomBar]：页面底部固定的栏（`AppActionBar`）
/// - [backgroundColor]：深色取景界面（拍题、框题）用 `AppCameraColors.background`，
///   顶栏的文字和图标随底色自动取对比色
/// - [showHeader]：false 时没有顶栏（首页、全屏相机）
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.title,
    this.leading,
    this.actions = const [],
    this.bottom,
    this.bottomBar,
    this.backgroundColor,
    this.background,
    this.showHeader = true,
    this.automaticallyImplyLeading = true,
    this.resizeToAvoidBottomInset = true,
  });

  final Widget body;
  final Widget? title;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? bottom;
  final Widget? bottomBar;
  final Color? backgroundColor;

  /// 铺满整页的装饰背景；对比色仍由 backgroundColor / 当前主题决定。
  final Widget? background;
  final bool showHeader;
  final bool automaticallyImplyLeading;
  final bool resizeToAvoidBottomInset;

  /// 顶栏最小高度：48 的图标按钮上下各留 8。
  static const double headerHeight = AppSizes.minTouchTarget + 2 * AppSpacing.s;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final backgroundColorValue = backgroundColor ?? context.appColors.canvas;

    Widget? header;
    if (showHeader) {
      final back = leading ?? _implicitBack(context);
      header = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FHeader.nested(
            titleAlignment: AlignmentDirectional.centerStart,
            style: FHeaderStyleDelta.delta(
              constraints: const BoxConstraints(minHeight: headerHeight),
              padding: const EdgeInsetsGeometryDelta.value(
                EdgeInsets.symmetric(
                  horizontal: AppSpacing.s,
                  vertical: AppSpacing.s,
                ),
              ),
              titleTextStyle: TextStyleDelta.value(
                context.textStyles.titleLarge!.copyWith(
                  color: _onBackground(backgroundColorValue, scheme),
                  height: 1,
                ),
              ),
              systemOverlayStyle: backgroundColorValue.computeLuminance() < 0.5
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
            ),
            prefixes: [?back],
            title: title ?? const SizedBox.shrink(),
            suffixes: actions,
          ),
          ?bottom,
        ],
      );
    }

    final scaffold = FScaffold(
      childPad: false,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      scaffoldStyle: FScaffoldStyleDelta.delta(
        backgroundColor: background == null
            ? backgroundColorValue
            : AppColors.transparent,
        footerDecoration: const DecorationDelta.value(BoxDecoration()),
      ),
      header: header,
      footer: bottomBar,
      child: body,
    );
    // 背景出现 / 消失时保持前景在同一位置，照片缩放、滚动等 State 不重建。
    return AppSurfaceScope(
      level: AppSurfaceLevel.canvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(child: background ?? const SizedBox.shrink()),
          scaffold,
        ],
      ),
    );
  }

  Color _onBackground(Color background, ColorScheme scheme) =>
      background.computeLuminance() < 0.5 &&
          scheme.brightness == Brightness.light
      ? AppCameraColors.onBackground
      : scheme.onSurface;

  Widget? _implicitBack(BuildContext context) {
    if (!automaticallyImplyLeading) return null;
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    if (!canPop) return null;
    final dark =
        backgroundColor != null && backgroundColor!.computeLuminance() < 0.5;
    return AppIconButton(
      icon: AppIcons.arrowBack,
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      kind: dark ? AppIconButtonKind.overlay : AppIconButtonKind.standard,
      onPressed: () => Navigator.maybePop(context),
    );
  }
}
