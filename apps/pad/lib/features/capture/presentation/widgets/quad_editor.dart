import 'package:flutter/material.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';

/// 框题编辑器：四个角都能单独拖动（任意四边形），拖动时在手指上方显示 2 倍放大镜。
class QuadEditor extends StatefulWidget {
  const QuadEditor({
    super.key,
    required this.image,
    required this.imageSize,
    required this.quad,
    required this.onChanged,
    this.onCornerMoved,
  });

  final ImageProvider image;
  final Size imageSize;
  final Quad quad;
  final ValueChanged<Quad> onChanged;

  /// 每次拖动结束时回调（埋点统计调整次数）。
  final VoidCallback? onCornerMoved;

  @override
  State<QuadEditor> createState() => _QuadEditorState();
}

class _QuadEditorState extends State<QuadEditor> {
  static const double _handleRadius = 14;
  static const double _hitRadius = 48;
  static const double _magnifierSize = 120;

  int? _activeCorner;
  Offset? _finger;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bounds = Offset.zero & constraints.biggest;
        final fitted = applyBoxFit(
          BoxFit.contain,
          widget.imageSize,
          bounds.size,
        );
        final rect = Alignment.center.inscribe(fitted.destination, bounds);

        Offset toLocal(Offset n) =>
            rect.topLeft + Offset(n.dx * rect.width, n.dy * rect.height);
        Offset toNormalized(Offset local) => Offset(
          (local.dx - rect.left) / rect.width,
          (local.dy - rect.top) / rect.height,
        );

        final corners = widget.quad.corners.map(toLocal).toList();
        final finger = _finger;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (details) {
            var best = -1;
            var bestDistance = _hitRadius;
            for (var i = 0; i < corners.length; i++) {
              final d = (corners[i] - details.localPosition).distance;
              if (d < bestDistance) {
                best = i;
                bestDistance = d;
              }
            }
            if (best >= 0) {
              setState(() {
                _activeCorner = best;
                _finger = details.localPosition;
              });
            }
          },
          onPanUpdate: (details) {
            final corner = _activeCorner;
            if (corner == null) return;
            setState(() => _finger = details.localPosition);
            widget.onChanged(
              widget.quad.withCorner(
                corner,
                toNormalized(details.localPosition),
              ),
            );
          },
          onPanEnd: (_) {
            if (_activeCorner != null) widget.onCornerMoved?.call();
            setState(() {
              _activeCorner = null;
              _finger = null;
            });
          },
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: rect,
                child: Image(
                  image: widget.image,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _QuadPainter(
                    corners: corners,
                    active: _activeCorner,
                    color: Theme.of(context).colorScheme.primary,
                    handleRadius: _handleRadius,
                  ),
                ),
              ),
              if (finger != null)
                Positioned(
                  left: finger.dx - _magnifierSize / 2,
                  top: finger.dy - _magnifierSize - 60,
                  child: const RawMagnifier(
                    size: Size.square(_magnifierSize),
                    magnificationScale: 2,
                    focalPointOffset: Offset(0, _magnifierSize / 2 + 60),
                    decoration: MagnifierDecoration(
                      shape: CircleBorder(
                        side: BorderSide(
                          color: AppCameraColors.onBackground,
                          width: 3,
                        ),
                      ),
                      shadows: [
                        BoxShadow(
                          color: AppCameraColors.handleShadow,
                          blurRadius: 8,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _QuadPainter extends CustomPainter {
  _QuadPainter({
    required this.corners,
    required this.active,
    required this.color,
    required this.handleRadius,
  });

  final List<Offset> corners;
  final int? active;
  final Color color;
  final double handleRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final polygon = Path()..addPolygon(corners, true);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        polygon,
      ),
      Paint()..color = AppCameraColors.cropScrim,
    );
    canvas.drawPath(
      polygon,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    for (var i = 0; i < corners.length; i++) {
      final isActive = i == active;
      canvas
        ..drawCircle(
          corners[i],
          handleRadius + (isActive ? 4 : 0),
          Paint()..color = AppCameraColors.onBackground,
        )
        ..drawCircle(
          corners[i],
          handleRadius + (isActive ? 4 : 0),
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4,
        );
    }
  }

  @override
  bool shouldRepaint(_QuadPainter old) =>
      old.corners != corners || old.active != active || old.color != color;
}
