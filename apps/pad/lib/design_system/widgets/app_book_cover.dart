import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/widgets.dart';

import '../app_colors.dart';
import '../tokens.dart';
import '../tokens/book.dart';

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
    canvas.drawRawPoints(PointMode.lines, points, grain);
  }

  @override
  bool shouldRepaint(_BookMaterialPainter old) => old.color != color;
}
