import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'spring.dart';

class Shimmer extends StatefulWidget {
  const Shimmer({
    super.key,
    required this.child,
    this.active = true,
    this.baseColor,
    this.highlightColor,
  });

  final Widget child;
  final bool active;

  final Color? baseColor;

  final Color? highlightColor;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.shimmer,
  );

  static const double _sweeping = 0.75;

  static const double _band = 0.4;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Shimmer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active && !context.reduceMotion) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Shader _shader(Rect bounds, Color base, Color highlight, bool moving) {
    if (!moving) {
      return LinearGradient(colors: [base, base]).createShader(bounds);
    }
    final progress = (_controller.value / _sweeping).clamp(0.0, 1.0);
    final center =
        -_band / 2 + (1 + _band) * AppMotion.sweep.transform(progress);
    final lead = (center - _band / 2).clamp(0.0, 1.0);
    final mid = center.clamp(0.0, 1.0);
    final tail = (center + _band / 2).clamp(0.0, 1.0);
    return LinearGradient(
      colors: [base, base, highlight, base, base],
      stops: [0, lead, mid, tail, 1],
    ).createShader(bounds);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final base = widget.baseColor ?? colors.onSurfaceVariant;
    final highlight = widget.highlightColor ?? colors.onSurface;
    final moving = widget.active && !context.reduceMotion;
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => _shader(bounds, base, highlight, moving),
        child: child,
      ),
    );
  }
}
