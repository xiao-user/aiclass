import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../feedback/app_feedback.dart';
import '../layout/surface_scope.dart';
import '../motion/draw_check.dart';
import '../motion/press_depth.dart';
import '../motion/shake.dart';
import '../motion/spring.dart';
import '../tokens.dart';

enum OptionVisual { idle, selected, correct, wrong, dimmed }

class AppOptionTile extends StatefulWidget {
  const AppOptionTile({
    super.key,
    required this.letter,
    required this.content,
    required this.visual,
    required this.onTap,
    required this.semanticsLabel,
    this.roomy = false,
    this.tutor = false,
  });

  final String letter;
  final Widget content;
  final OptionVisual visual;

  final VoidCallback? onTap;

  final String semanticsLabel;

  final bool roomy;
  final bool tutor;

  @override
  State<AppOptionTile> createState() => _AppOptionTileState();
}

class _AppOptionTileState extends State<AppOptionTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  int _shake = 0;

  static final _popScale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.06), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 1.06, end: 0.98), weight: 35),
    TweenSequenceItem(tween: Tween(begin: 0.98, end: 1.0), weight: 35),
  ]);

  void _tap() {
    context.feedback.fire(FeedbackEvent.select);
    widget.onTap?.call();
  }

  @override
  void didUpdateWidget(AppOptionTile old) {
    super.didUpdateWidget(old);
    if (widget.visual == old.visual || context.reduceMotion) return;
    if (widget.visual == OptionVisual.correct) _pop.forward(from: 0);
    if (widget.visual == OptionVisual.wrong) _shake++;
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = context.colors;
    final visual = widget.visual;
    final success = context.tone(AppTone.success);
    final corrective = context.tone(AppTone.corrective);

    final (Color fill, Color accent, Color text) = switch (visual) {
      OptionVisual.idle || OptionVisual.dimmed => (
        context.nestedFill,
        widget.tutor
            ? scheme.onSurface.withValues(alpha: 0.05)
            : scheme.outlineVariant,
        scheme.onSurface,
      ),
      OptionVisual.selected => (
        scheme.primaryContainer,
        context.appColors.brandFill,
        scheme.onPrimaryContainer,
      ),
      OptionVisual.correct => (
        success.container,
        success.marker,
        success.onContainer,
      ),
      OptionVisual.wrong => (
        corrective.container,
        corrective.marker,
        corrective.onContainer,
      ),
    };
    final interactive =
        widget.onTap != null &&
        (visual == OptionVisual.idle || visual == OptionVisual.selected);
    final edgeColor =
        visual == OptionVisual.idle || visual == OptionVisual.dimmed
        ? accent
        : Color.lerp(fill, accent, 0.5)!;

    Widget badge() {
      final Widget inner;
      if (!widget.roomy && visual == OptionVisual.correct) {
        inner = const DrawCheck(
          color: AppPalette.paperWhite,
          size: AppIconSizes.s,
        );
      } else if (!widget.roomy && visual == OptionVisual.wrong) {
        inner = const Icon(
          AppIcons.corrective,
          size: AppIconSizes.s,
          color: AppPalette.paperWhite,
        );
      } else {
        inner = Text(
          widget.letter,
          style: context.textStyles.titleSmall?.copyWith(
            fontSize: widget.tutor ? AppFontSizes.tutorOption : null,
            color: switch (visual) {
              OptionVisual.selected ||
              OptionVisual.correct ||
              OptionVisual.wrong => AppPalette.paperWhite,
              _ => scheme.onSurfaceVariant,
            },
          ),
        );
      }
      final badgeFill = switch (visual) {
        OptionVisual.correct => success.marker,
        OptionVisual.wrong => corrective.marker,
        OptionVisual.selected => context.tone(AppTone.brand).marker,
        _ =>
          widget.tutor
              ? scheme.surfaceContainerLowest
              : Color.alphaBlend(
                  scheme.onSurface.withValues(alpha: 0.08),
                  fill,
                ),
      };
      return AnimatedContainer(
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        width: widget.roomy
            ? AppSizes.practiceOptionBadge
            : AppSizes.optionBadge,
        height: widget.roomy
            ? AppSizes.practiceOptionBadge
            : AppSizes.optionBadge,
        alignment: Alignment.center,
        decoration: widget.roomy || widget.tutor
            ? ShapeDecoration(
                color: badgeFill,
                shape: widget.tutor ? AppShapes.image : AppShapes.control,
              )
            : BoxDecoration(color: badgeFill, shape: BoxShape.circle),
        child: inner,
      );
    }

    final shape = widget.roomy
        ? AppShapes.panel
        : widget.tutor
        ? AppShapes.card
        : AppShapes.control;
    final body = AnimatedContainer(
      duration: context.motion(AppMotion.fast),
      curve: AppMotion.standard,
      constraints: BoxConstraints(
        minHeight: widget.tutor
            ? context.scaled(AppSizes.tutorOptionHeight)
            : widget.roomy
            ? context.scaled(AppSizes.practiceOptionHeight)
            : AppSizes.buttonLarge,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: widget.tutor
            ? AppSpacing.l + AppSpacing.xs
            : widget.roomy
            ? AppSpacing.l
            : AppSpacing.m,
        vertical: widget.tutor
            ? AppSpacing.l
            : widget.roomy
            ? AppSpacing.m
            : AppSpacing.s,
      ),
      decoration: ShapeDecoration(color: fill, shape: shape),
      child: Row(
        children: [
          badge(),
          const SizedBox(width: AppSpacing.m),
          Expanded(
            child: DefaultTextStyle.merge(
              style:
                  (widget.roomy
                          ? context.textStyles.bodyLarge
                          : context.textStyles.bodyLarge)
                      ?.copyWith(
                        color: text,
                        fontSize: widget.tutor
                            ? AppFontSizes.tutorOption
                            : null,
                      ),
              child: widget.content,
            ),
          ),
          if (widget.roomy &&
              (visual == OptionVisual.selected ||
                  visual == OptionVisual.correct ||
                  visual == OptionVisual.wrong)) ...[
            const SizedBox(width: AppSpacing.m),
            Icon(
              visual == OptionVisual.wrong
                  ? AppIcons.corrective
                  : AppIcons.success,
              color: accent,
              size: AppIconSizes.m,
            ),
          ],
        ],
      ),
    );

    final tile = AnimatedBuilder(
      animation: _pop,
      builder: (context, child) =>
          Transform.scale(scale: _popScale.evaluate(_pop), child: child),
      child: Shake(
        trigger: _shake,
        child: PressDepth(
          depth: widget.tutor ? AppSizes.tutorOptionDepth : AppSizes.pressDepth,
          enabled: interactive,
          shape: shape,
          edgeColor: edgeColor,
          child: body,
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: interactive,
      selected:
          visual == OptionVisual.selected || visual == OptionVisual.correct,
      label: widget.semanticsLabel,
      onTap: interactive ? _tap : null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: interactive ? _tap : null,
        child: Opacity(
          opacity: visual == OptionVisual.dimmed
              ? (widget.roomy ? 0.75 : 0.55)
              : 1,
          child: tile,
        ),
      ),
    );
  }
}
