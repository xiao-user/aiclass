import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import 'spring.dart';

/// 一道光扫过 [child]（通常是一行文字），表示"正在做"。
///
/// 底色是弱化的文字色（`onSurfaceVariant`），亮的一道是 `onSurface`，宽约文字的 40%，
/// 从左扫到右，一轮 [AppMotion.shimmer]，每轮之间有一小段停顿。
/// [child] 自己的颜色不起作用：颜色由底色和这道光决定（只用 [child] 画出的形状和透明度）。
/// [active] 为 false、"减少动态效果"时只有底色，不扫；`TickerMode` 关闭时暂停。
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

  /// 默认 `onSurfaceVariant`。
  final Color? baseColor;

  /// 默认 `onSurface`。
  final Color? highlightColor;

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.shimmer,
  );

  /// 一轮里光在扫的这一段占多长（剩下的是停顿）。
  static const double _sweeping = 0.75;

  /// 光带的宽度（占文字宽度）。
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
    // 光带的中心从文字左边的外面走到右边的外面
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
