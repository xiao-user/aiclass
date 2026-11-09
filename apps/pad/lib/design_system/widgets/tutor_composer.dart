import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../layout/surface_scope.dart';
import '../tokens.dart';
import 'app_button.dart';
import 'app_chip.dart';

/// The persistent, quiet surface from the tutoring composer reference.
class AppTutorSurface extends StatelessWidget {
  const AppTutorSurface({
    super.key,
    required this.child,
    this.blackOverlay = false,
  });
  final Widget child;
  final bool blackOverlay;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: AppShapes.pill,
      gradient: _surfaceGradient(context, tinted: blackOverlay),
      shadows: [_surfaceShadow(context)],
    ),
    child: child,
  );
}

LinearGradient _surfaceGradient(BuildContext context, {bool tinted = false}) {
  final colors = context.colors;
  Color surface(Color color) =>
      tinted ? Color.alphaBlend(AppTutorColors.capsuleOverlay, color) : color;
  return LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      surface(colors.surfaceContainerLowest.withValues(alpha: 0.7)),
      surface(
        Color.lerp(
          colors.surfaceContainerLowest,
          colors.primaryContainer,
          0.15,
        )!.withValues(alpha: 0.7),
      ),
    ],
  );
}

BoxShadow _surfaceShadow(BuildContext context) => BoxShadow(
  color: context.colors.primary.withValues(alpha: 0.05),
  blurRadius: AppSizes.tutorSurfaceShadowBlur,
);

/// Quick replies stay light, while the hint retains its brand emphasis.
class AppTutorQuickAction extends StatelessWidget {
  const AppTutorQuickAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.emphasis = false,
    this.helper,
    this.size = AppButtonSize.medium,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool emphasis;
  final String? helper;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = emphasis ? colors.primary : colors.onSurface;
    Widget surface(bool pressed) => DecoratedBox(
      decoration: ShapeDecoration(
        color: emphasis
            ? Color.lerp(
                colors.primaryContainer,
                colors.primary,
                pressed ? 0.1 : 0,
              )!
            : null,
        gradient: emphasis ? null : _surfaceGradient(context, tinted: true),
        shape: AppShapes.pill,
        shadows: [_surfaceShadow(context)],
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: size.height),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.l + AppSpacing.xs,
            vertical: AppSpacing.s,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: AppIconSizes.s, color: foreground),
                const SizedBox(width: AppSpacing.xs),
              ],
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: context.textStyles.labelLarge?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (helper != null)
                      Text(
                        helper!,
                        style: context.textStyles.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return AppTouchHeight(
      child: FTappable.static(
        onPress: onPressed,
        semanticsLabel: [label, ?helper].join('，'),
        builder: (context, variants, _) => Opacity(
          opacity: onPressed == null ? 0.5 : 1,
          child: surface(variants.contains(FTappableVariant.pressed)),
        ),
      ),
    );
  }
}

/// A keyboard/send slot; it deliberately keeps the existing text workflow.
class AppTutorComposerButton extends StatelessWidget {
  const AppTutorComposerButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.primary = false,
    this.size = AppButtonSize.medium,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool primary;
  final AppButtonSize size;

  @override
  Widget build(BuildContext context) => FTooltip(
    tipBuilder: (context, _) => Text(tooltip),
    child: AppTouchTarget(
      visualHeight: size.height,
      onTap: onPressed,
      child: FTappable.static(
        behavior: HitTestBehavior.opaque,
        semanticsLabel: tooltip,
        onPress: () {
          context.feedback.fire(FeedbackEvent.press);
          onPressed();
        },
        builder: (context, variants, _) => AppTutorSurface(
          blackOverlay: true,
          child: Opacity(
            opacity: variants.contains(FTappableVariant.pressed) ? 0.7 : 1,
            child: SizedBox(
              width: size.height,
              height: size.height,
              child: Icon(
                icon,
                size: size.iconSize,
                color: primary
                    ? context.colors.primary
                    : context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A single persistent disclosure below the tutoring composer.
class AppTutorAttribution extends StatelessWidget {
  const AppTutorAttribution({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    textAlign: TextAlign.center,
    style: context.textStyles.labelSmall?.copyWith(
      fontSize: AppFontSizes.tutorAttribution,
      height: 1,
      fontWeight: FontWeight.w400,
      color: context.colors.onSurfaceVariant,
    ),
  );
}

/// A distinct bottom module; decoration assets keep their original slots.
class AppTutorResponsePanel extends StatefulWidget {
  const AppTutorResponsePanel({
    super.key,
    required this.child,
    this.scrollable = true,
    this.floating = false,
    this.padding,
  });
  final Widget child;
  final bool scrollable;
  final bool floating;
  final EdgeInsetsGeometry? padding;

  @override
  State<AppTutorResponsePanel> createState() => _AppTutorResponsePanelState();
}

class _AppTutorResponsePanelState extends State<AppTutorResponsePanel> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppSurfaceScope(
    // 面板是"块"，里面的选项、卡片、输入框用嵌入层（03 第 2.7 节）
    level: AppSurfaceLevel.block,
    child: DecoratedBox(
      decoration: ShapeDecoration(
        color: context.appColors.block,
        shape: widget.floating ? AppShapes.panel : AppShapes.tutorSheet,
        shadows: [
          BoxShadow(
            color: context.colors.shadow.withValues(alpha: 0.05),
            blurRadius: AppSpacing.m,
            offset: const Offset(0, -AppSpacing.xs),
          ),
        ],
      ),
      child: ClipRSuperellipse(
        borderRadius: widget.floating ? AppRadii.panel : AppRadii.tutorSheet,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(child: _ResponseGlows()),
              ),
            ),
            Padding(
              padding:
                  widget.padding ??
                  const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.xl,
                    AppSpacing.xl,
                    AppSpacing.xxl + AppSpacing.m,
                  ),
              child: !widget.scrollable
                  ? widget.child
                  : Scrollbar(
                      controller: _scroll,
                      child: SingleChildScrollView(
                        controller: _scroll,
                        child: widget.child,
                      ),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ResponseGlows extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scale = bounds.maxWidth / AppSizes.tutorGlowCanvasWidth;
      return Opacity(
        opacity: Theme.of(context).brightness == Brightness.dark ? 0.15 : 0.4,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (asset, x, y, width, height) in const [
              ('glow-right', 702.3, -92.7, 858.4, 248.4),
              ('glow-center-left', 167.47, -93.1, 666.819, 248.804),
              ('glow-center', 117.855, -98.7, 1180.45, 247.872),
              ('glow-left', -600.7, -92.7, 1269.4, 248.4),
            ])
              Positioned(
                left: x * scale,
                top: y * scale,
                width: width * scale,
                height: height * scale,
                child: Image.asset(
                  'assets/tutor/$asset.png',
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                ),
              ),
          ],
        ),
      );
    },
  );
}
