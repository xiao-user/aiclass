import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import 'circle_selection.dart';

/// 仅用于显示的独立图层，不能进入截图或写回 InkController。
class CircleSelectionGlow extends StatefulWidget {
  const CircleSelectionGlow({super.key, required this.selection});
  final CircleSelection selection;
  @override
  State<CircleSelectionGlow> createState() => _CircleSelectionGlowState();
}

class _CircleSelectionGlowState extends State<CircleSelectionGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: AppMotion.shimmer,
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!context.reduceMotion && TickerMode.valuesOf(context).enabled) {
      if (!_animation.isAnimating) _animation.repeat();
    } else {
      _animation.stop();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: context.reduceMotion
        ? const SizedBox.shrink()
        : CustomPaint(
            painter: _GlowPainter(
              widget.selection,
              _animation,
              context.colors.primary,
            ),
          ),
  );
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.selection, this.animation, this.color)
    : super(repaint: animation);
  final CircleSelection selection;
  final Animation<double> animation;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = selection.bounds;
    final height = rect.height * .4;
    final top = rect.top - height + (rect.height + height) * animation.value;
    final band = Rect.fromLTWH(rect.left, top, rect.width, height);
    canvas.save();
    canvas.clipPath(selection.path);
    canvas.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0),
            color.withValues(alpha: .16),
            color.withValues(alpha: 0),
          ],
        ).createShader(band),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) =>
      selection != oldDelegate.selection ||
      color != oldDelegate.color ||
      animation != oldDelegate.animation;
}
