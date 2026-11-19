import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app_colors.dart';
import '../app_tone.dart';
import '../motion/flipping_book.dart';
import '../motion/rotating_pages.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import 'app_button.dart';
import 'app_progress.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppSpinner(size: AppIconSizes.l),
          if (message != null) ...[
            const SizedBox(height: AppSpacing.l),
            Text(message!, style: context.textStyles.bodyLarge),
          ],
        ],
      ),
    );
  }
}

enum ThinkingVisual { book, pages }

class ThinkingView extends StatelessWidget {
  const ThinkingView({
    super.key,
    required this.message,
    this.deep = false,
    this.visual = ThinkingVisual.book,
    this.playing = true,
  });

  final String message;
  final ThinkingVisual visual;
  final bool playing;

  final bool deep;

  static const double _captionHeight = 96;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = constraints.maxHeight - context.scaled(_captionHeight);
        final pages = visual == ThinkingVisual.pages;
        final aspect = pages ? RotatingPages.aspect : FlippingBook.aspect;
        final size = math.min(
          pages ? AppSizes.loadingPages : AppSizes.loadingBook,
          math.max(
            AppSizes.minTouchTarget * 2,
            math.min(constraints.maxWidth * 0.9, room / aspect),
          ),
        );
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (pages)
                RotatingPages(size: size, playing: playing)
              else
                FlippingBook(expanded: deep, size: size, playing: playing),
              const SizedBox(height: AppSpacing.l),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
                child: Semantics(
                  liveRegion: true,
                  child: _SwitchingText(
                    message,
                    style: context.textStyles.bodyLarge,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SwitchingText extends StatefulWidget {
  const _SwitchingText(this.text, {required this.style});

  final String text;
  final TextStyle? style;

  @override
  State<_SwitchingText> createState() => _SwitchingTextState();
}

class _SwitchingTextState extends State<_SwitchingText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    value: 1,
  );

  late String _shown = widget.text;
  String? _pending;

  @override
  void initState() {
    super.initState();
    _fade.addStatusListener(_onStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = context.reduceMotion;
    _fade.duration = context.motion(AppMotion.normal);
    _fade.reverseDuration = context.motion(AppMotion.fast);
    if (reduce && _pending != null) {
      _fade.stop();
      _fade.value = 1;
      _shown = _pending!;
      _pending = null;
    } else if (reduce && _fade.value < 1) {
      _fade.value = 1;
    }
  }

  @override
  void didUpdateWidget(_SwitchingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.text == oldWidget.text) return;
    if (context.reduceMotion) {
      _fade.stop();
      _fade.value = 1;
      _shown = widget.text;
      _pending = null;
      return;
    }
    if (widget.text == _shown) {
      _pending = null;
      if (_fade.isAnimating) _fade.forward();
      return;
    }
    _pending = widget.text;
    if (_fade.isAnimating) return;
    if (_fade.value <= 0) {
      _swap();
    } else {
      _fade.reverse();
    }
  }

  void _onStatus(AnimationStatus status) {
    if (!mounted || _pending == null) return;
    if (status == AnimationStatus.dismissed) {
      _swap();
    } else if (status == AnimationStatus.completed) {
      _fade.reverse();
    }
  }

  void _swap() {
    setState(() {
      _shown = _pending!;
      _pending = null;
    });
    _fade.forward();
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: Text(_shown, style: widget.style, textAlign: TextAlign.center),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryLabel,
    this.onSecondary,
    this.tone = AppTone.brand,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  final AppTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(tone);
    return Center(
      child: Padding(
        padding: AppInsets.cardRoomy,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.container,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: AppIconSizes.hero,
                child: Icon(icon, size: AppIconSizes.xl, color: colors.accent),
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              title,
              style: context.textStyles.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: AppSpacing.s),
              Text(
                message!,
                style: context.textStyles.bodyLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.xl),
              AppButton.primary(label: actionLabel, onPressed: onAction),
            ],
            if (secondaryLabel != null && onSecondary != null) ...[
              const SizedBox(height: AppSpacing.s),
              AppButton.text(label: secondaryLabel, onPressed: onSecondary),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    return EmptyView(
      icon: AppIcons.cloudOff,
      title: message,
      actionLabel: retryLabel,
      onAction: onRetry,
      secondaryLabel: secondaryLabel,
      onSecondary: onSecondary,
      tone: AppTone.hint,
    );
  }
}
