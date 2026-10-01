import 'package:flutter/material.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';

/// 相机预览上实时标出的纸张：半透明的四边形加四个角点（capture.md「实时找边」）。
///
/// 放在 `CameraPreview` 的 child 里，和预览画面一样大；[quad] 按预览画面归一化。
/// 位置变化时滑过去，出现、消失时淡入淡出。
class LiveQuadOverlay extends StatefulWidget {
  const LiveQuadOverlay({super.key, required this.quad});

  /// 要标出的纸张；null 表示不标。
  final Quad? quad;

  @override
  State<LiveQuadOverlay> createState() => _LiveQuadOverlayState();
}

class _LiveQuadOverlayState extends State<LiveQuadOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _move = AnimationController(
    vsync: this,
    value: 1,
  );
  Quad? _from;
  Quad? _to;

  @override
  void initState() {
    super.initState();
    _from = _to = widget.quad;
  }

  @override
  void didUpdateWidget(LiveQuadOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.quad;
    // 消失时停在最后的位置淡出
    if (next == null || next == oldWidget.quad) return;
    if (oldWidget.quad == null || _to == null) {
      // 重新出现：直接出现在新位置，不从上次消失的地方滑过来
      _from = _to = next;
      _move.value = 1;
      return;
    }
    _from = _current;
    _to = next;
    _move
      ..duration = context.motion(AppMotion.fast)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  Quad? get _current {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return to;
    final t = AppMotion.standard.transform(_move.value);
    final a = from.corners;
    final b = to.corners;
    final c = [for (var i = 0; i < 4; i++) Offset.lerp(a[i], b[i], t)!];
    return Quad(c[0], c[1], c[2], c[3]);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: widget.quad == null ? 0 : 1,
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        child: AnimatedBuilder(
          animation: _move,
          builder: (context, _) {
            final quad = _current;
            return quad == null
                ? const SizedBox.expand()
                : CustomPaint(
                    size: Size.infinite,
                    painter: _LiveQuadPainter(quad),
                  );
          },
        ),
      ),
    );
  }
}

class _LiveQuadPainter extends CustomPainter {
  const _LiveQuadPainter(this.quad);

  final Quad quad;

  @override
  void paint(Canvas canvas, Size size) {
    final points = [
      for (final c in quad.corners)
        Offset(c.dx * size.width, c.dy * size.height),
    ];
    final outline = Path()..addPolygon(points, true);
    final stroke = Paint()
      ..color = AppCameraColors.detection
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(outline, Paint()..color = AppCameraColors.detectionFill)
      ..drawPath(outline, stroke);
    for (final p in points) {
      canvas
        ..drawCircle(p, 7, Paint()..color = AppCameraColors.onBackground)
        ..drawCircle(p, 7, stroke);
    }
  }

  @override
  bool shouldRepaint(_LiveQuadPainter oldDelegate) => oldDelegate.quad != quad;
}
