import 'dart:ui' show PointMode;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../app_design_scope.dart';
import '../tokens.dart';

/// 枢纽页的外壳：深色主题 + 靛蓝背景 + 浅色状态栏图标。
///
/// 枢纽页固定是深色的（不随系统浅色 / 深色变化），所以里面的 `AppButton`、`AppChip`、`TagChip`、
/// `MasteryRing` 等现成组件会自动取深色的值。背景是静态的，没有循环动画。
class HubScope extends StatelessWidget {
  const HubScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppDarkScope(
      child: Builder(
        builder: (context) {
          final text = Theme.of(context).textTheme.bodyMedium;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: DefaultTextStyle(
              style: (text ?? const TextStyle()).copyWith(
                color: HubPalette.onHub,
              ),
              child: IconTheme(
                data: const IconThemeData(color: HubPalette.onHub),
                child: Stack(
                  fit: StackFit.expand,
                  children: [const HubBackdrop(), child],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 枢纽页的背景：靛蓝竖向渐变 + 三团模糊的光 + 极淡的点阵。画一次就不再变。
class HubBackdrop extends StatelessWidget {
  const HubBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return const RepaintBoundary(
      child: CustomPaint(painter: _BackdropPainter(), child: SizedBox.expand()),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter();

  /// 点阵的间距和点的大小：装饰，不是布局间距。
  static const double _dotGap = 28;
  static const double _dotSize = 1.6;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [HubPalette.backdropTop, HubPalette.backdropBottom],
        ).createShader(rect),
    );

    final reach = size.longestSide;
    void glow(Offset center, double radius, Color color, double alpha) {
      final bounds = Rect.fromCircle(center: center, radius: radius);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = RadialGradient(
            colors: [
              color.withValues(alpha: alpha),
              color.withAlpha(0),
            ],
          ).createShader(bounds),
      );
    }

    glow(
      Offset(size.width * 0.9, 0),
      reach * 0.55,
      HubPalette.glowViolet,
      0.28,
    );
    glow(Offset(0, size.height), reach * 0.6, HubPalette.glowBlue, 0.26);
    glow(
      Offset(size.width * 0.55, size.height * 0.62),
      reach * 0.3,
      HubPalette.glowTeal,
      0.12,
    );

    final dots = <Offset>[
      for (var y = _dotGap / 2; y < size.height; y += _dotGap)
        for (var x = _dotGap / 2; x < size.width; x += _dotGap) Offset(x, y),
    ];
    canvas.drawPoints(
      PointMode.points,
      dots,
      Paint()
        ..color = HubPalette.onHub.withValues(alpha: 0.035)
        ..strokeWidth = _dotSize
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) => false;
}
