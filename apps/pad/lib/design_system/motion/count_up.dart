import 'package:flutter/widgets.dart';

import 'spring.dart';

/// 数字滚动：值变化时从旧值滚到新值（第一次出现时从 [from] 滚上来）。
/// 等宽数字，滚动时不抖。[format] 把数字变成要显示的文字（百分比、整数）。
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.from = 0,
    this.style,
  });

  final double value;
  final String Function(double value) format;
  final double from;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final spring = AppSprings.bouncy;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: from, end: value),
      duration: context.springDuration(spring),
      curve: spring.curve,
      builder: (context, v, _) => Text(
        format(v),
        style: (style ?? const TextStyle()).copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
