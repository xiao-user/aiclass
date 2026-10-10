import 'package:flutter/widgets.dart';

import '../tokens.dart';
import 'spring.dart';

/// 有分量的按压：控件下面有一条"底边"，按下去时控件下沉盖住它，松手弹簧回弹。
///
/// 只负责动画和底边；点击、焦点、无障碍仍由里面的控件负责。用 [Listener] 看指针，
/// 不会和里面的手势抢。底边占 [depth] 的高度（始终留出这块空间，按下时布局不跳动）。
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

  /// 底边的颜色（比本体深一档）；透明表示没有底边（描边按钮、文字按钮）。
  final Color edgeColor;
  final double depth;

  /// 底边的形状，和本体一样（默认控件的超椭圆圆角）。
  final ShapeBorder shape;

  /// false 时不响应按压，底边收起（禁用的按钮是平的）。
  final bool enabled;

  /// 底边那一层的 key：测试里要找"本体的底色"时用它把底边排除掉（底边和本体都是带形状的底）。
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
            // 父级的约束原样给本体：放在撑满宽度的列里时本体也撑满，底边和本体一样宽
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

/// 比 [base] 深一档的颜色：给 [PressDepth] 做底边。浅色（浅底的按钮）压得轻一些。
Color edgeOf(Color base) {
  final hsl = HSLColor.fromColor(base);
  final drop = hsl.lightness > 0.7 ? 0.10 : 0.14;
  return hsl.withLightness((hsl.lightness - drop).clamp(0.0, 1.0)).toColor();
}
