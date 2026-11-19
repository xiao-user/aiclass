import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';

class PressDepth extends StatefulWidget {
  const PressDepth({
    super.key,
    required this.child,
    required this.edgeColor,
    this.depth = AppSizes.pressDepth,
    this.shape = AppShapes.control,
    this.enabled = true,
  });

  final Widget child;

  final Color edgeColor;
  final double depth;

  final ShapeBorder shape;

  final bool enabled;

  static const edgeKey = ValueKey<String>('press-depth-edge');

  @override
  State<PressDepth> createState() => _PressDepthState();
}

class _PressDepthState extends State<PressDepth>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
  );
  int _pointers = 0;

  void _animateTo(double target) {
    final reduce = context.reduceMotion;
    if (reduce) {
      _controller.value = target;
      return;
    }
    _controller.animateTo(
      target,
      duration: AppSprings.snappy.duration,
      curve: AppSprings.snappy.curve,
    );
  }

  void _down(PointerDownEvent _) {
    if (!widget.enabled) return;
    _pointers++;
    _animateTo(1);
  }

  void _up(PointerEvent _) {
    if (_pointers > 0) _pointers--;
    if (_pointers == 0) _animateTo(0);
  }

  @override
  void didUpdateWidget(PressDepth old) {
    super.didUpdateWidget(old);
    if (!widget.enabled && _controller.value != 0) _controller.value = 0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final edgeVisible = widget.enabled && widget.edgeColor.a > 0;
    return Listener(
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Padding(
        padding: EdgeInsets.only(bottom: widget.depth),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) => Stack(
            fit: StackFit.passthrough,
            clipBehavior: Clip.none,
            children: [
              if (edgeVisible)
                Positioned.fill(
                  child: Transform.translate(
                    offset: Offset(0, widget.depth),
                    child: DecoratedBox(
                      key: PressDepth.edgeKey,
                      decoration: ShapeDecoration(
                        color: widget.edgeColor,
                        shape: widget.shape,
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(0, _controller.value * widget.depth),
                child: child,
              ),
            ],
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

Color edgeOf(Color base) =>
    Color.alphaBlend(AppPalette.black.withValues(alpha: 0.18), base);
