import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';

class LiveQuadOverlay extends StatefulWidget {
  const LiveQuadOverlay({super.key, required this.quad});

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
    if (next == null || next == oldWidget.quad) return;
    if (oldWidget.quad == null || _to == null) {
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
