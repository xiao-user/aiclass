import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';

/// 翻页书封面与构思页片共用的透光材质。调用方决定轮廓与整体透明度。
@immutable
class ThinkingCoverMaterial {
  const ThinkingCoverMaterial({
    required this.cyan,
    required this.mint,
    required this.light,
  });

  factory ThinkingCoverMaterial.of(BuildContext context) {
    final dark = context.colors.brightness == Brightness.dark;
    final base = context.colors.surface;
    Color cover(Color value) => dark ? Color.lerp(base, value, 0.68)! : value;
    return ThinkingCoverMaterial(
      cyan: cover(ThinkingPalette.coverCyan),
      mint: cover(ThinkingPalette.coverMint),
      light: cover(ThinkingPalette.coverLight),
    );
  }

  final Color cyan;
  final Color mint;
  final Color light;

  /// 在调用方裁好的轮廓内绘制，与原翻页书封面使用相同的两层渐变。
  void paint(Canvas canvas, Rect face) {
    canvas.drawRect(
      face,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [cyan, mint],
        ).createShader(face),
    );
    canvas.drawRect(
      face,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(1, 0.5),
          radius: 0.75,
          colors: [light, light.withValues(alpha: 0)],
        ).createShader(face),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ThinkingCoverMaterial &&
      other.cyan == cyan &&
      other.mint == mint &&
      other.light == light;

  @override
  int get hashCode => Object.hash(cyan, mint, light);
}
