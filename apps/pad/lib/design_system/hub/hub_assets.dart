import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// 底部主导航素材：用户提供的 icon3 原色透明图标。
abstract final class HubAssets {
  static const home = 'assets/navigation/home.png';
  static const practice = 'assets/navigation/practice.png';
  static const graph = 'assets/navigation/graph.png';
  static const mistakes = 'assets/navigation/mistakes.png';
  static const me = 'assets/navigation/me.png';
}

/// 已有透明插图，不描绘占位；根据实际展示尺寸解码。
class HubIllustration extends StatelessWidget {
  const HubIllustration({super.key, required this.asset});

  final String asset;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final extent = math.min(constraints.maxWidth, constraints.maxHeight);
      return SizedBox.expand(
        child: Image.asset(
          asset,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          cacheWidth: (extent * MediaQuery.devicePixelRatioOf(context)).ceil(),
        ),
      );
    },
  );
}
