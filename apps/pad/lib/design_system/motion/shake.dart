import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'spring.dart';

/// 左右抖几下再停（答错时的选项块）。[trigger] 每加一，抖一次；"减少动态效果"时不抖。
/// 衰减的正弦：4 次来回，400 ms，幅度 [extent]。
class Shake extends StatefulWidget {
  const Shake({
    super.key,
    required this.child,
    required this.trigger,
    this.extent = 8,
  });

  final Widget child;
  final int trigger;

  /// 最大偏移（dp），这是动效幅度，不是布局间距。
  final double extent;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
  );

  static const _duration = Duration(milliseconds: 400);
  static const _cycles = 4;

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger && !context.reduceMotion) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final dx =
            math.sin(t * _cycles * 2 * math.pi) * (1 - t) * widget.extent;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
