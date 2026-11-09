import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../tokens/book.dart';

/// 同色系课本封面：曲面书脊与柔和受光，没有外围描线。
/// 阴影和实体侧面统一由 AppBookObject 负责。
class AppBookCover extends StatelessWidget {
  const AppBookCover({
    super.key,
    required this.title,
    required this.subtitle,
    required this.color,
    this.note,
  });

  final String title, subtitle;
  final AppBookColor color;

  /// 题数下面的一行小字（例如"2 道待复习"）。没有就留空行但不显示，
  /// 这样各本书的标题和题数位置一致。
  final String? note;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _BookMaterialPainter(color),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.l,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Spacer(),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.textStyles.headlineSmall?.copyWith(
                color: color.foreground,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(flex: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: context.textStyles.bodyMedium?.copyWith(
                color: color.foreground,
              ),
            ),
            // 小字永远占一行（没有时只占位不画），免得有它的书把题数顶高
            Visibility(
              visible: note != null,
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Text(
                note ?? ' ',
                textAlign: TextAlign.center,
                style: context.textStyles.bodySmall?.copyWith(
                  color: color.foreground,
                ),
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    ),
  );
}

/// 同一纵向材质上叠装订曲面受光，不画外围描线。
class _BookMaterialPainter extends CustomPainter {
  const _BookMaterialPainter(this.color);
  final AppBookColor color;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas.drawRect(
      bounds,
      Paint()..shader = color.gradient.createShader(bounds),
    );
    final spine = Rect.fromLTWH(
      0,
      0,
      size.width * AppBookMetrics.spineShare,
      size.height,
    );
    canvas.drawRect(
      spine,
      Paint()
        ..shader = LinearGradient(
          colors: [
            color.ink.withValues(alpha: .34),
            AppPalette.paperWhite.withValues(
              alpha: AppBookMetrics.spineHighlight,
            ),
            color.ink.withValues(alpha: .16),
            AppPalette.paperWhite.withValues(alpha: .24),
            color.ink.withValues(alpha: AppBookMetrics.spineShade),
            color.ink.withValues(alpha: 0),
          ],
          stops: const [0, .16, .32, .59, .76, 1],
        ).createShader(spine),
    );
    // 固定纤维方向，模拟参考书封的细微横向质感；只在材质重绘时生成。
    final random = math.Random(7);
    final grain = Paint()
      ..color = AppPalette.paperWhite.withValues(
        alpha: AppBookMetrics.surfaceGrainAlpha,
      )
      ..strokeWidth = AppBookMetrics.surfaceGrainWidth;
    final lines = (size.height / AppBookMetrics.surfaceGrainSpacing).ceil();
    final points = Float32List(lines * 4);
    for (var i = 0; i < lines; i++) {
      final y = i * AppBookMetrics.surfaceGrainSpacing;
      points[i * 4] = spine.right + random.nextDouble() * size.width * .22;
      points[i * 4 + 1] = y;
      points[i * 4 + 2] = size.width * (.66 + random.nextDouble() * .32);
      points[i * 4 + 3] = y;
    }
    // 一次提交所有纤维线（原来每条线一次 drawLine，一本书一百多次）
    canvas.drawRawPoints(PointMode.lines, points, grain);
  }

  @override
  bool shouldRepaint(_BookMaterialPainter old) => old.color != color;
}
