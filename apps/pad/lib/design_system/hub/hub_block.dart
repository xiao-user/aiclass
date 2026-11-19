import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../feedback/app_feedback.dart';
import '../perf/perf_scope.dart';
import '../tokens.dart';
import '../widgets/app_chip.dart';
import '../widgets/mastery_ring.dart';
import 'art_slot.dart';
import 'hub_block_scope.dart';

class HubBlock extends StatelessWidget {
  const HubBlock({
    super.key,
    required this.hue,
    this.title,
    this.subtitle,
    this.detail,
    this.detailMaxLines = 3,
    this.value,
    this.icon,
    this.inlineHeader = false,
    this.art,
    this.backgroundArt,
    this.footer,
    this.onTap,
    this.featured = false,
    this.neutral = false,
    this.semanticsLabel,
    this.subtitleMaxLines,
    this.child,
    this.builder,
  }) : assert(child == null || builder == null, 'child 和 builder 只能传一个');

  final HubHue hue;
  final String? title;
  final String? subtitle;

  final Widget? detail;
  final int detailMaxLines;

  final String? value;

  final IconData? icon;

  final bool inlineHeader;

  final Widget? art;

  final ArtSlot? backgroundArt;

  final Widget? footer;

  final VoidCallback? onTap;

  final bool featured;

  final bool neutral;

  final String? semanticsLabel;

  final int? subtitleMaxLines;

  final Widget? child;

  final Widget Function(BuildContext context, BoxConstraints inner)? builder;

  static const double artMinBlockWidth = 280;

  static const double _inlineBadgeMinInnerWidth = 220;

  static const double _stackedMinInnerHeight = 170;
  static const double _stackedArtMinInnerHeight = 240;

  static const double _artMinHeight = 72;

  EdgeInsets get _padding =>
      EdgeInsets.all(featured ? AppSpacing.xl : AppSpacing.l);

  String? get _label =>
      semanticsLabel ?? [?title, ?value, ?subtitle].join('，').nullIfEmpty;

  @override
  Widget build(BuildContext context) {
    Widget surface({required bool pressed}) => _HubSurface(
      featured: featured,
      neutral: neutral,
      hue: hue,
      pressed: pressed,
      backgroundArt: backgroundArt,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inner = BoxConstraints(
            maxWidth: constraints.maxWidth - _padding.horizontal,
            maxHeight: constraints.maxHeight - _padding.vertical,
          );
          final content =
              child ??
              builder?.call(context, inner) ??
              _standard(context, inner, constraints.maxWidth);
          return Padding(padding: _padding, child: content);
        },
      ),
    );

    if (onTap == null) return surface(pressed: false);
    return FTappable(
      behavior: HitTestBehavior.opaque,
      semanticsLabel: _label,
      onPress: onTap,
      builder: (context, variants, _) =>
          surface(pressed: variants.contains(FTappableVariant.pressed)),
    );
  }

  Widget _standard(
    BuildContext context,
    BoxConstraints inner,
    double blockWidth,
  ) {
    final styles = context.textStyles;
    final titleStyle = (featured ? styles.headlineSmall : styles.titleLarge)
        ?.copyWith(color: context.hubBlockText);
    final subtitleStyle = (featured ? styles.bodyLarge : styles.bodyMedium)
        ?.copyWith(color: context.hubBlockSecondary);

    final wideArt =
        AssetSlot.available(art) &&
        blockWidth >= context.scaled(artMinBlockWidth);
    final narrow = inner.maxWidth < context.scaled(_inlineBadgeMinInnerWidth);
    final tall = inner.maxHeight >= context.scaled(_stackedMinInnerHeight);
    final tallArt =
        AssetSlot.available(art) &&
        !wideArt &&
        inner.maxHeight >= context.scaled(_stackedArtMinInnerHeight);

    final spoken = onTap != null && semanticsLabel == null;
    Widget quiet(Widget w) => spoken ? ExcludeSemantics(child: w) : w;

    final titleText = title == null
        ? null
        : quiet(
            Text(
              title!,
              style: titleStyle,
              maxLines: featured || tall ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
    Widget? head;
    if (icon != null && (!narrow || inlineHeader)) {
      head = Row(
        children: [
          _IconBadge(icon: icon!),
          if (titleText != null) ...[
            const SizedBox(width: AppSpacing.m),
            Expanded(child: titleText),
          ],
        ],
      );
    } else if (icon != null && tall) {
      head = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IconBadge(icon: icon!),
          if (titleText != null) ...[
            const SizedBox(height: AppSpacing.s),
            titleText,
          ],
        ],
      );
    } else {
      head = titleText;
    }

    final subtitleText = detail != null
        ? SizedBox(
            height:
                MediaQuery.textScalerOf(context)
                    .scale(AppFontSizes.bodyMedium) *
                (subtitleStyle?.height ?? 1.55) *
                detailMaxLines,
            child: detail,
          )
        : subtitle == null
        ? null
        : quiet(
            _FitText(
              subtitle!,
              style: subtitleStyle,
              maxLines: subtitleMaxLines ?? (featured ? 3 : 2),
            ),
          );

    if (!AssetSlot.available(art)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, available) {
                final showTopIcon =
                    !inlineHeader &&
                    tall &&
                    icon != null &&
                    available.maxHeight >=
                        context.scaled(
                          AppIconSizes.l +
                              AppSpacing.m +
                              AppFontSizes.titleLarge *
                                  (titleStyle?.height ?? 1.4),
                        );
                final compactHeader =
                    (tall && !showTopIcon) ||
                    available.maxHeight < context.scaled(AppIconSizes.l);
                final compactHead = Row(
                  children: [
                    if (icon != null) ...[
                      Icon(
                        AppIcons.filled(icon!),
                        size: AppIconSizes.m,
                        color: context.hubBlockText,
                      ),
                      const SizedBox(width: AppSpacing.m),
                    ],
                    if (title != null)
                      Expanded(
                        child: quiet(
                          Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: styles.titleMedium?.copyWith(
                              color: context.hubBlockText,
                            ),
                          ),
                        ),
                      ),
                  ],
                );
                return Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showTopIcon) ...[
                      Icon(
                        AppIcons.filled(icon!),
                        size: AppIconSizes.l,
                        color: context.hubBlockText,
                      ),
                      const SizedBox(height: AppSpacing.m),
                    ],
                    if (showTopIcon)
                      ?titleText
                    else if (compactHeader)
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.bottomStart,
                          child: SizedBox(
                            width: available.maxWidth,
                            child: compactHead,
                          ),
                        ),
                      )
                    else
                      ?head,
                    if (value != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      quiet(
                        Text(
                          value!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              (tall
                                      ? styles.displaySmall
                                      : styles.headlineSmall)
                                  ?.copyWith(color: context.hubBlockText),
                        ),
                      ),
                    ],
                    if (subtitleText != null) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Flexible(child: subtitleText),
                    ],
                  ],
                );
              },
            ),
          ),
          if (footer != null) ...[
            const SizedBox(height: AppSpacing.m),
            Align(alignment: AlignmentDirectional.centerStart, child: footer),
          ],
        ],
      );
    }

    final footerRow = footer == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: AppSpacing.s),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: footer,
            ),
          );

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ?head,
        if (subtitleText != null) ...[
          const SizedBox(height: AppSpacing.xs),
          if (tallArt)
            subtitleText
          else
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: subtitleText,
              ),
            ),
        ] else if (!tallArt)
          const Spacer(),
        if (tallArt)
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) =>
                  constraints.maxHeight < context.scaled(_artMinHeight)
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.s,
                      ),
                      child: art,
                    ),
            ),
          ),
        if (!wideArt) ?footerRow,
      ],
    );

    if (!wideArt) return text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Row(
            children: [
              Expanded(flex: 3, child: text),
              const SizedBox(width: AppSpacing.m),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: AlignmentDirectional.bottomEnd,
                  child: art,
                ),
              ),
            ],
          ),
        ),
        ?footerRow,
      ],
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

class _HubSurface extends StatelessWidget {
  const _HubSurface({
    required this.featured,
    required this.neutral,
    required this.hue,
    required this.pressed,
    required this.child,
    this.backgroundArt,
  });

  final bool featured;
  final bool neutral;
  final HubHue hue;
  final bool pressed;
  final Widget child;
  final ArtSlot? backgroundArt;

  @override
  Widget build(BuildContext context) {
    return HubBlockScope(
      highlighted: featured && !neutral,
      colored: !neutral || (backgroundArt?.ready ?? false),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: neutral
              ? HubPalette.blockFill
              : (featured ? HubHue.blue : hue).fill,
          shape: AppShapes.hubBlock,
        ),
        child: ClipRSuperellipse(
          borderRadius: AppRadii.hubBlock,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: pressed ? HubPalette.pressedOverlay : null,
            ),
            child: backgroundArt?.ready == true
                ? Stack(
                    fit: StackFit.passthrough,
                    children: [
                      Positioned.fill(
                        child: HubArtBackdrop(slot: backgroundArt!),
                      ),
                      child,
                    ],
                  )
                : child,
          ),
        ),
      ),
    );
  }
}

class HubGlassCard extends StatelessWidget {
  const HubGlassCard({
    super.key,
    required this.child,
    this.onTap,
    this.selected = false,
    this.padding = AppInsets.card,
  });

  final Widget child;
  final VoidCallback? onTap;
  final bool selected;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    Widget card({bool pressed = false}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: pressed
            ? HubPalette.glassStrong
            : selected
            ? HubPalette.selectedFill
            : HubPalette.glassFill,
        shape: AppShapes.card,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return card();
    return FTappable.static(
      onPress: onTap,
      builder: (context, variants, _) =>
          card(pressed: variants.contains(FTappableVariant.pressed)),
    );
  }
}

enum HubPanelStyle { glass, deep, overlay }

class HubPanel extends StatelessWidget {
  const HubPanel({
    super.key,
    required this.child,
    this.style = HubPanelStyle.glass,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final HubPanelStyle style;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final overlay = style == HubPanelStyle.overlay;
    final panel = DecoratedBox(
      decoration: ShapeDecoration(
        color: switch (style) {
          HubPanelStyle.glass => HubPalette.glassFill,
          HubPanelStyle.deep => HubPalette.panelFill,
          HubPanelStyle.overlay => HubPalette.overlayFill,
        },
        shape: overlay ? AppShapes.card : AppShapes.panel,
      ),
      child: ClipRSuperellipse(
        borderRadius: overlay ? AppRadii.card : AppRadii.panel,
        child: Padding(padding: padding, child: child),
      ),
    );
    if (!overlay || !context.perfTier.panelShadow) return panel;
    return CustomPaint(
      painter: const _SteppedShadow(
        shape: AppShapes.card,
        color: HubPalette.overlayShadow,
      ),
      child: panel,
    );
  }
}

class _SteppedShadow extends CustomPainter {
  const _SteppedShadow({required this.shape, required this.color});

  final ShapeBorder shape;

  final Color color;

  static const _steps = [
    (32.0, .034),
    (26.4, .036),
    (20.8, .060),
    (15.2, .089),
    (9.6, .116),
    (4.0, .115),
  ];
  static const _dy = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).shift(const Offset(0, _dy));
    for (final (spread, weight) in _steps) {
      canvas.drawPath(
        shape.getOuterPath(rect.inflate(spread)),
        Paint()..color = color.dimmed(weight),
      );
    }
  }

  @override
  bool shouldRepaint(_SteppedShadow old) =>
      old.shape != shape || old.color != color;
}

class HubProgressBar extends StatelessWidget {
  const HubProgressBar({super.key, required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${(value * 100).round()}%',
      excludeSemantics: true,
      child: SizedBox(
        height: AppSizes.progressBarHeight,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value.clamp(0.0, 1.0)),
          duration: context.motion(AppMotion.slow),
          curve: AppMotion.standard,
          builder: (context, t, _) => DecoratedBox(
            decoration: ShapeDecoration(
              color: context.hubBlockTrack,
              shape: const StadiumBorder(),
            ),
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: t,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: context.hubBlockText,
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HubBlockHeader extends StatelessWidget {
  const HubBlockHeader({
    super.key,
    required this.title,
    this.icon,
    this.maxLines = 1,
    this.large = false,
  });

  final String title;
  final IconData? icon;
  final int maxLines;

  final bool large;

  @override
  Widget build(BuildContext context) {
    final styles = context.textStyles;
    final text = Text(
      title,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: (large ? styles.headlineSmall : styles.titleLarge)?.copyWith(
        color: context.hubBlockText,
      ),
    );
    if (icon == null) return text;
    return Row(
      children: [
        _IconBadge(icon: icon!),
        const SizedBox(width: AppSpacing.m),
        Expanded(child: text),
      ],
    );
  }
}

class HubMasteryRing extends StatelessWidget {
  const HubMasteryRing({
    super.key,
    required this.value,
    this.size = AppSizes.masteryRingSmall,
    this.emptyLabel = '—',
  });

  final double? value;
  final double size;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    return MasteryRing(
      value: value,
      size: size,
      emptyLabel: emptyLabel,
      colors: MasteryRingColors(
        fill: context.hubBlockText,
        track: context.hubBlockTrack,
        label: context.hubBlockText,
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Icon(
      AppIcons.filled(icon),
      size: AppIconSizes.l,
      color: context.hubBlockText,
    );
  }
}

class _FitText extends StatelessWidget {
  const _FitText(this.text, {required this.style, required this.maxLines});

  final String text;
  final TextStyle? style;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        var lines = maxLines;
        if (constraints.maxHeight.isFinite) {
          final fontSize = style?.fontSize ?? AppFontSizes.bodyMedium;
          final lineHeight =
              MediaQuery.textScalerOf(context).scale(fontSize) *
              (style?.height ?? 1.4);
          if (constraints.maxHeight < lineHeight) {
            return const SizedBox.shrink();
          }
          lines = (constraints.maxHeight / lineHeight).floor().clamp(
            1,
            maxLines,
          );
        }
        return Text(
          text,
          style: style,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}

enum HubPillAppearance { standard, graphFilter }

class HubPill extends StatelessWidget {
  const HubPill({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.glass = false,
    this.selected = false,
    this.action = false,
    this.appearance = HubPillAppearance.standard,
  });

  final HubPillAppearance appearance;

  final String label;
  final IconData? icon;

  final IconData? trailingIcon;
  final VoidCallback? onTap;

  final bool action;

  final bool selected;

  final bool glass;

  @override
  Widget build(BuildContext context) {
    final graphFilter = appearance == HubPillAppearance.graphFilter;
    final actionable = !graphFilter && (action || onTap != null);
    final cardAction = actionable && !glass;
    final foreground = context.hubBlockText;
    final fill = graphFilter ? HubPalette.graphChipFill : context.hubBlockChip;
    Widget pill({bool pressed = false}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: pressed
            ? HubPalette.glassStrong
            : selected
            ? HubPalette.selectedFill
            : (glass ? HubPalette.glassFill : fill),
        shape: AppShapes.pill,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: cardAction ? context.scaled(AppSizes.hubActionMinWidth) : 0,
          minHeight: actionable
              ? AppSizes.hubActionHeight
              : AppSizes.hubPillHeight,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: cardAction ? AppSpacing.l : AppSpacing.m,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(
                  !glass && !graphFilter ? AppIcons.filled(icon!) : icon!,
                  size: actionable ? AppIconSizes.s : AppIconSizes.xs,
                  color: foreground,
                ),
                SizedBox(width: actionable ? AppSpacing.s : AppSpacing.xs),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (actionable
                              ? context.textStyles.labelLarge
                              : context.textStyles.labelMedium)
                          ?.copyWith(
                            color: foreground,
                            fontWeight: selected || actionable
                                ? FontWeight.w700
                                : null,
                          ),
                ),
              ),
              if (trailingIcon != null) ...[
                SizedBox(width: actionable ? AppSpacing.s : AppSpacing.xs),
                Icon(
                  trailingIcon,
                  size: actionable ? AppIconSizes.s : AppIconSizes.xs,
                  color: foreground,
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (onTap == null) return pill();
    return AppTouchHeight(
      child: FTappable.static(
        selected: selected,
        semanticsLabel: label,
        excludeSemantics: true,
        onPress: onTap,
        builder: (context, variants, _) =>
            pill(pressed: variants.contains(FTappableVariant.pressed)),
      ),
    );
  }
}

class HubActionPill extends StatelessWidget {
  const HubActionPill({
    super.key,
    required this.label,
    this.onPressed,
    this.expand = false,
    this.preserveForeground = false,
  });

  final bool preserveForeground;

  final String label;

  final VoidCallback? onPressed;

  final bool expand;

  @override
  Widget build(BuildContext context) {
    final light = preserveForeground && context.hubHighlighted;
    final foreground = light ? HubPalette.blockAccent : HubPalette.onAction;
    Widget pill({bool pressed = false}) => DecoratedBox(
      decoration: ShapeDecoration(
        color: light
            ? AppPalette.paperWhite
            : context.hubHighlighted
            ? (pressed ? HubPalette.glassStrong : HubPalette.chipFill)
            : null,
        gradient: context.hubHighlighted
            ? null
            : LinearGradient(
                colors: [
                  HubPalette.actionTop,
                  pressed ? HubPalette.actionTop : HubPalette.actionBottom,
                ],
              ),
        shape: const StadiumBorder(),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: AppSizes.hubActionHeight,
          minWidth: context.scaled(AppSizes.hubActionMinWidth),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
          child: Row(
            mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textStyles.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              Icon(
                AppIcons.arrowForward,
                size: AppIconSizes.s,
                color: foreground,
              ),
            ],
          ),
        ),
      ),
    );

    final callback = onPressed;
    if (callback == null) return pill();
    return FTappable(
      behavior: HitTestBehavior.opaque,
      semanticsLabel: label,
      excludeSemantics: true,
      onPress: () {
        context.feedback.fire(FeedbackEvent.press);
        callback();
      },
      builder: (context, variants, _) =>
          pill(pressed: variants.contains(FTappableVariant.pressed)),
    );
  }
}
