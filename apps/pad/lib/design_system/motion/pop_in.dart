import 'package:flutter/widgets.dart';

import 'spring.dart';

class PopIn extends StatelessWidget {
  const PopIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.from = 0.6,
    this.spring,
    this.play = true,
  });

  final Widget child;
  final Duration delay;
  final double from;
  final AppSpring? spring;

  final bool play;

  @override
  Widget build(BuildContext context) {
    final spring = this.spring ?? AppSprings.bouncy;
    return _Delayed(
      delay: delay,
      play: play,
      builder: (context, ready, playing) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ready ? 1 : 0),
        duration: ready && playing
            ? context.springDuration(spring)
            : Duration.zero,
        curve: spring.curve,
        child: child,
        builder: (context, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(scale: from + (1 - from) * t, child: child),
        ),
      ),
    );
  }
}

class StaggerIn extends StatelessWidget {
  const StaggerIn({
    super.key,
    required this.child,
    required this.index,
    this.rise = 12,
    this.play = true,
  });

  final Widget child;
  final int index;

  final bool play;

  final double rise;

  @override
  Widget build(BuildContext context) {
    final spring = AppSprings.gentle;
    return _Delayed(
      delay: AppStagger.step * index.clamp(0, AppStagger.maxSteps),
      play: play,
      builder: (context, ready, playing) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: ready ? 1 : 0),
        duration: ready && playing
            ? context.springDuration(spring)
            : Duration.zero,
        curve: spring.curve,
        child: child,
        builder: (context, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - t) * rise),
            child: child,
          ),
        ),
      ),
    );
  }
}

abstract final class AppStagger {
  static const Duration step = Duration(milliseconds: 40);

  static const int maxSteps = 8;
}

class _Delayed extends StatefulWidget {
  const _Delayed({
    required this.delay,
    required this.play,
    required this.builder,
  });

  final Duration delay;
  final bool play;
  final Widget Function(BuildContext context, bool ready, bool playing) builder;

  @override
  State<_Delayed> createState() => _DelayedState();
}

class _DelayedState extends State<_Delayed> {
  bool _ready = false;
  bool _started = false;

  bool _playing = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _playing = widget.play;
    if (context.reduceMotion || !_playing) {
      _ready = true;
      return;
    }
    Future<void>.delayed(widget.delay, () {
      if (mounted) setState(() => _ready = true);
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _ready, _playing);
}
