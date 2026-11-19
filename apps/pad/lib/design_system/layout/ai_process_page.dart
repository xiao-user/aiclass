import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../app_colors.dart';
import '../motion/book_glow.dart';
import '../motion/grapheme_reveal.dart';
import '../motion/pop_in.dart';
import '../motion/shimmer.dart';
import '../tokens.dart';
import '../widgets/ai_status_line.dart';
import '../widgets/app_button.dart';
import '../widgets/thinking_background.dart';
import '../window_size.dart';
import 'app_scaffold.dart';

@immutable
class AiProcessStep {
  const AiProcessStep({
    required this.label,
    this.running = false,
    this.clean = true,
  });

  final String label;

  final bool running;

  final bool clean;
}

class AiProcessPage extends StatelessWidget {
  const AiProcessPage({
    super.key,
    required this.title,
    required this.onBack,
    this.subtitle,
    this.steps = const [],
    this.content,
    this.announce,
  });

  final String title;
  final String? subtitle;
  final List<AiProcessStep> steps;
  final Widget? content;
  final String? announce;
  final VoidCallback onBack;

  static const int _leftFlex = 5;
  static const int _rightFlex = 6;

  static const double _backLane =
      AppSpacing.l + AppSizes.minTouchTarget + AppSpacing.l;

  @override
  Widget build(BuildContext context) {
    final header = Semantics(
      liveRegion: true,
      excludeSemantics: true,
      label: announce ?? title,
      child: _Header(title: title, subtitle: subtitle),
    );
    final right = content;
    final body = context.windowSize.atLeastExpanded && right != null
        ? _wide(
            header,
            _progress(context, const EdgeInsets.only(bottom: AppSpacing.l)),
            right,
          )
        : _narrow(
            header,
            _progress(context, const EdgeInsets.only(top: AppSpacing.xl)),
            right,
          );
    return AppScaffold(
      showHeader: false,
      background: const ThinkingBackground(),
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(child: body),
            Positioned(
              top: AppSpacing.l,
              left: AppSpacing.l,
              child: AppIconButton(
                kind: AppIconButtonKind.paper,
                icon: AppIcons.arrowBack,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: onBack,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progress(BuildContext context, EdgeInsets padding) => AnimatedSize(
    duration: context.motion(AppMotion.normal),
    curve: AppMotion.standard,
    alignment: Alignment.topCenter,
    child: steps.isEmpty
        ? const SizedBox(width: double.infinity)
        : Padding(
            padding: padding,
            child: StaggerIn(index: 0, child: _Steps(steps: steps)),
          ),
  );

  Widget _wide(Widget header, Widget progress, Widget right) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.processMaxWidth),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: _backLane,
            vertical: AppSpacing.xxl,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: _leftFlex,
                child: _CenteredScroll(child: header),
              ),
              const SizedBox(width: AppSpacing.xxl),
              Expanded(
                flex: _rightFlex,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      progress,
                      Flexible(child: right),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _narrow(Widget header, Widget progress, Widget? below) {
    return _CenteredScroll(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        _backLane,
        AppSpacing.l,
        AppSpacing.xxl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSizes.preparingMaxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            progress,
            if (below != null) ...[const SizedBox(height: AppSpacing.l), below],
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: BookGlow(
            size: context.windowSize.isCompact
                ? AppSizes.preparingBookCompact
                : AppSizes.preparingBook,
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        Shimmer(
          baseColor: colors.onSurface,
          highlightColor: colors.primary,
          child: GraphemeRevealText.text(
            title,
            style: styles.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        if (subtitle case final text?) ...[
          const SizedBox(height: AppSpacing.s),
          Text(
            text,
            textAlign: TextAlign.center,
            style: styles.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.steps});

  final List<AiProcessStep> steps;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: context.colors.surfaceContainerLowest,
        shape: AppShapes.card,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, step) in steps.indexed)
              KeyedSubtree(
                key: ValueKey(index),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: StaggerIn(
                    index: 0,
                    child: AiStatusLine(
                      label: step.label,
                      running: step.running,
                      style: context.textStyles.bodyMedium,
                      doneIcon: step.clean ? AppIcons.check : AppIcons.hint,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CenteredScroll extends StatelessWidget {
  const _CenteredScroll({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (constraints.maxHeight - padding.vertical).clamp(
              0,
              double.infinity,
            ),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class AiProcessCard extends StatelessWidget {
  const AiProcessCard({
    super.key,
    required this.title,
    required this.child,
    this.meta,
    this.fade = true,
  });

  final String title;
  final String? meta;
  final Widget child;
  final bool fade;

  static const double stackedShare = 0.38;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final styles = context.textStyles;
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounded = constraints.hasBoundedHeight;
        final limit = bounded
            ? double.infinity
            : MediaQuery.sizeOf(context).height * stackedShare;
        final Widget body = fade
            ? _FadedClip(
                maxHeight: limit,
                fade: colors.surfaceContainerLowest,
                child: child,
              )
            : ConstrainedBox(
                constraints: BoxConstraints(maxHeight: limit),
                child: Center(heightFactor: 1, child: child),
              );
        return DecoratedBox(
          decoration: ShapeDecoration(
            color: colors.surfaceContainerLowest,
            shape: AppShapes.card,
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.l),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: styles.titleMedium),
                if (meta case final text?) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    text,
                    style: styles.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.m),
                if (bounded) Flexible(child: body) else body,
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FadedClip extends StatefulWidget {
  const _FadedClip({
    required this.maxHeight,
    required this.fade,
    required this.child,
  });

  final double maxHeight;
  final Color fade;
  final Widget child;

  @override
  State<_FadedClip> createState() => _FadedClipState();
}

class _FadedClipState extends State<_FadedClip> {
  bool _overflows = false;

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) {
        final overflows = notification.metrics.maxScrollExtent > 0;
        if (overflows != _overflows) setState(() => _overflows = overflows);
        return false;
      },
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: widget.child,
            ),
          ),
          if (_overflows)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: AppSpacing.xxl,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [widget.fade.withValues(alpha: 0), widget.fade],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
