import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../tokens.dart';

/// 让 [child] 的某几条边渐隐，提示"这个方向还有内容，可以继续拖"（图谱的局部细则图装不下时用）。
///
/// [left]、[top]、[right]、[bottom] 为 true 的边，往里 [extent] 的一段从透明渐变到不透明；
/// 其余边不变。用遮罩（`BlendMode.dstIn`），不依赖背景色，玻璃、渐变背景上都能用。
/// 结构固定：四条边都不渐隐时也包着遮罩（遮罩是全不透明的），所以边在拖动中亮起、熄灭不会让里面的
/// 画布（`InteractiveViewer`）被重建而断掉手势。
class HubEdgeFade extends StatelessWidget {
  const HubEdgeFade({
    super.key,
    required this.child,
    this.left = false,
    this.top = false,
    this.right = false,
    this.bottom = false,
    this.extent = AppSpacing.xxl,
  });

  final Widget child;
  final bool left, top, right, bottom;

  /// 渐隐的宽度。
  final double extent;

  static const _clear = Color(0x00000000);
  static const _solid = Color(0xFF000000);

  Shader _shader(
    Rect bounds, {
    required bool horizontal,
    required bool start,
    required bool end,
  }) {
    final length = horizontal ? bounds.width : bounds.height;
    // 太短的画布两头的渐隐最多各占一半，不会交叠
    final fraction = length <= 0 ? 0.0 : math.min(extent / length, 0.5);
    return LinearGradient(
      begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
      end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
      colors: [start ? _clear : _solid, _solid, _solid, end ? _clear : _solid],
      stops: [0, start ? fraction : 0, end ? 1 - fraction : 1, 1],
    ).createShader(bounds);
  }

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) =>
          _shader(bounds, horizontal: true, start: left, end: right),
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) =>
            _shader(bounds, horizontal: false, start: top, end: bottom),
        child: child,
      ),
    );
  }
}
