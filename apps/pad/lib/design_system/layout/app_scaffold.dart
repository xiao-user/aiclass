import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../widgets/app_button.dart';
import 'surface_scope.dart';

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

  final Widget? background;
  final bool showHeader;
  final bool automaticallyImplyLeading;
  final bool resizeToAvoidBottomInset;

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
