import 'package:flutter/widgets.dart';

import 'spring.dart';

/// 弹出：从 [from] 的大小弹簧式放大到 1（可以冲过头再回落），同时淡入。
/// 用于徽章、对勾、结果数字。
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

  /// false 时直接显示，不做动画（恢复出来的内容不该重播）。只在第一次构建时看这个值。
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

/// 错开入场：每个元素晚 [AppStagger.step] × [index] 开始，从下方升起并淡入。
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

  /// false 时直接显示，不做动画（恢复出来的内容不该重播）。只在第一次构建时看这个值。
  final bool play;

  /// 起始时往下偏移多少（dp），这是动效幅度，不是布局间距。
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

/// 错开入场的节奏。
abstract final class AppStagger {
  static const Duration step = Duration(milliseconds: 40);

  /// 列表再长，最晚的一项也不会等超过这么多档。
  static const int maxSteps = 8;
}

/// 等一小会儿再把 `ready` 变成 true（第一帧是 false，之后才开始动画）。
/// "减少动态效果"时立刻就绪；`play` 为 false 时也立刻就绪，并且 `playing` 是 false（不做动画）。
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

  /// 第一次构建时定下来：之后 `play` 再变也不改，免得动画做到一半被打断。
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
