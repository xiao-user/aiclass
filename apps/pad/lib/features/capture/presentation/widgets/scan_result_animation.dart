import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../domain/capture_models.dart';
import '../../domain/homography.dart';
import 'cover_fit.dart';

Future<ui.Image> decodeRawPixels(RawPixels pixels) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels.rgba,
    pixels.width,
    pixels.height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

class ShutterFlash extends StatelessWidget {
  const ShutterFlash({super.key});

  @override
  Widget build(BuildContext context) {
    if (context.reduceMotion) return const SizedBox.shrink();
    return IgnorePointer(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0.8, end: 0),
        duration: context.motion(AppMotion.fast),
        curve: AppMotion.standard,
        builder: (context, alpha, _) => ColoredBox(
          color: AppCameraColors.onBackground.withValues(alpha: alpha),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class ScanResultAnimation extends StatefulWidget {
  const ScanResultAnimation({
    super.key,
    required this.photo,
    required this.paper,
    required this.quad,
    required this.frameAspectRatio,
    required this.thumbnail,
    required this.onDone,
    this.turns = 0,
  });

  final ui.Image photo;

  final ui.Image paper;

  final Quad quad;

  final int turns;

  final double frameAspectRatio;

  final Rect thumbnail;

  final VoidCallback onDone;

  @visibleForTesting
  static Rect flatRect(Size size, double aspectRatio) =>
      _ScanPainter.flatRect(size, aspectRatio);

  @override
  State<ScanResultAnimation> createState() => _ScanResultAnimationState();
}

class _ScanResultAnimationState extends State<ScanResultAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  late final _Mesh _mesh = _Mesh(widget.photo, widget.quad);

  Interval _flatten = const Interval(0, 0);
  Interval _wipe = const Interval(0, 0);
  Interval _shrink = const Interval(0, 0);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    final flatten = context.springDuration(AppSprings.gentle);
    final wipe = context.motion(AppMotion.slow);
    final hold = context.motion(AppMotion.fast);
    final shrink = context.springDuration(AppSprings.gentle);
    final total = flatten + wipe + hold + shrink;
    if (total == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onDone();
      });
      return;
    }
    double at(Duration d) => d.inMicroseconds / total.inMicroseconds;
    _flatten = Interval(0, at(flatten), curve: AppSprings.gentle.curve);
    _wipe = Interval(
      at(flatten),
      at(flatten + wipe),
      curve: AppMotion.standard,
    );
    _shrink = Interval(
      at(flatten + wipe + hold),
      1,
      curve: AppSprings.gentle.curve,
    );
    _controller
      ..duration = total
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) widget.onDone();
      })
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _mesh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AbsorbPointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ScanPainter(
            animation: _controller,
            flatten: _flatten,
            wipe: _wipe,
            shrink: _shrink,
            photo: widget.photo,
            paper: widget.paper,
            quad: widget.quad,
            turns: widget.turns % 4,
            frameAspectRatio: widget.frameAspectRatio,
            thumbnail: widget.thumbnail,
            mesh: _mesh,
          ),
        ),
      ),
    );
  }
}

class _Mesh {
  _Mesh(ui.Image photo, Quad quad) {
    final size = Size(photo.width.toDouble(), photo.height.toDouble());
    final pixels = [
      for (final c in quad.corners)
        Offset(c.dx * size.width, c.dy * size.height),
    ];
    final map = Homography.fromQuads(_unit, pixels);
    ok = map != null;
    const points = (cells + 1) * (cells + 1);
    texture = Float32List(points * 2);
    if (map != null) {
      var k = 0;
      for (var j = 0; j <= cells; j++) {
        for (var i = 0; i <= cells; i++) {
          final p = map.map(Offset(i / cells, j / cells));
          texture[k++] = p.dx;
          texture[k++] = p.dy;
        }
      }
    }
    indices = Uint16List(cells * cells * 6);
    var n = 0;
    for (var j = 0; j < cells; j++) {
      for (var i = 0; i < cells; i++) {
        final a = j * (cells + 1) + i;
        final b = a + 1;
        final c = a + cells + 1;
        final d = c + 1;
        indices[n++] = a;
        indices[n++] = b;
        indices[n++] = c;
        indices[n++] = b;
        indices[n++] = d;
        indices[n++] = c;
      }
    }
    shader = ui.ImageShader(
      photo,
      ui.TileMode.clamp,
      ui.TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );
  }

  static const int cells = 14;
  static const List<Offset> _unit = [
    Offset.zero,
    Offset(1, 0),
    Offset(1, 1),
    Offset(0, 1),
  ];

  late final bool ok;
  late final Float32List texture;
  late final Uint16List indices;
  late final ui.ImageShader shader;

  void dispose() => shader.dispose();
}

class _ScanPainter extends CustomPainter {
  _ScanPainter({
    required this.animation,
    required this.flatten,
    required this.wipe,
    required this.shrink,
    required this.photo,
    required this.paper,
    required this.quad,
    required this.turns,
    required this.frameAspectRatio,
    required this.thumbnail,
    required this.mesh,
  }) : super(repaint: animation);

  final Animation<double> animation;
  final Interval flatten;
  final Interval wipe;
  final Interval shrink;
  final ui.Image photo;
  final ui.Image paper;
  final Quad quad;
  final int turns;
  final double frameAspectRatio;
  final Rect thumbnail;
  final _Mesh mesh;

  static const double _fill = 0.8;

  static const double _scrim = 0.8;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final v = animation.value;
    final lift = flatten.transform(v);
    final sweep = wipe.transform(v).clamp(0.0, 1.0);
    final drop = shrink.transform(v).clamp(0.0, 1.0);

    final frame = coverRect(size, frameAspectRatio);
    final corners = [
      for (final c in quad.corners)
        Offset(
          frame.left + c.dx * frame.width,
          frame.top + c.dy * frame.height,
        ),
    ];
    final paperAspect = paper.width / paper.height;
    final flat = flatRect(size, paperAspect);
    final flatCorners = [
      flat.topLeft,
      flat.topRight,
      flat.bottomRight,
      flat.bottomLeft,
    ];

    final still = 1 - drop;
    if (still > 0) {
      canvas
        ..drawImageRect(
          photo,
          Offset.zero & Size(photo.width.toDouble(), photo.height.toDouble()),
          frame,
          Paint()
            ..color = AppCameraColors.background.withValues(alpha: still)
            ..filterQuality = FilterQuality.medium,
        )
        ..drawRect(
          Offset.zero & size,
          Paint()
            ..color = AppCameraColors.background.withValues(
              alpha: _scrim * lift.clamp(0.0, 1.0) * still,
            ),
        );
    }

    if (drop > 0) {
      _paintShrinking(canvas, flat, drop);
      return;
    }

    final dest = _destination(corners, flatCorners, lift);
    _paintWarped(canvas, dest);

    if (sweep > 0) {
      final revealed = flat.top + flat.height * sweep;
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(flat.left, flat.top, flat.right, revealed))
        ..drawImageRect(
          paper,
          Offset.zero & Size(paper.width.toDouble(), paper.height.toDouble()),
          flat,
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore();
      _paintScanLine(canvas, flat, revealed, sweep);
    }

    final outline = 1 - sweep;
    if (outline > 0) _paintOutline(canvas, dest, outline);
  }

  List<Offset> _destination(
    List<Offset> corners,
    List<Offset> flatCorners,
    double lift,
  ) {
    if (turns == 0) {
      return [
        for (var i = 0; i < 4; i++)
          Offset.lerp(corners[i], flatCorners[i], lift)!,
      ];
    }
    final center = flatCorners.reduce((a, b) => a + b) / 4;
    final start = corners.reduce((a, b) => a + b) / 4;
    final middle = Offset.lerp(start, center, lift)!;
    final angle = turns * math.pi / 2 * lift;
    final cosine = math.cos(angle);
    final sine = math.sin(angle);
    final result = <Offset>[];
    for (var i = 0; i < 4; i++) {
      final target = _turned(flatCorners[(i + turns) % 4] - center, -turns);
      final shape = Offset.lerp(corners[i] - start, target, lift)!;
      result.add(
        middle +
            Offset(
              shape.dx * cosine - shape.dy * sine,
              shape.dx * sine + shape.dy * cosine,
            ),
      );
    }
    return result;
  }

  static Offset _turned(Offset v, int quarters) {
    switch (quarters % 4) {
      case 1:
        return Offset(-v.dy, v.dx);
      case 2:
        return Offset(-v.dx, -v.dy);
      case 3:
        return Offset(v.dy, -v.dx);
    }
    return v;
  }

  void _paintWarped(Canvas canvas, List<Offset> dest) {
    if (!mesh.ok) return;
    final map = Homography.fromQuads(_Mesh._unit, dest);
    if (map == null) return;
    const cells = _Mesh.cells;
    final positions = Float32List((cells + 1) * (cells + 1) * 2);
    var k = 0;
    for (var j = 0; j <= cells; j++) {
      for (var i = 0; i <= cells; i++) {
        final p = map.map(Offset(i / cells, j / cells));
        positions[k++] = p.dx;
        positions[k++] = p.dy;
      }
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: mesh.texture,
      indices: mesh.indices,
    );
    canvas.drawVertices(
      vertices,
      BlendMode.srcOver,
      Paint()..shader = mesh.shader,
    );
    vertices.dispose();
  }

  void _paintOutline(Canvas canvas, List<Offset> points, double alpha) {
    final stroke = Paint()
      ..color = AppCameraColors.detection.withValues(alpha: alpha)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(Path()..addPolygon(points, true), stroke);
    for (final p in points) {
      canvas
        ..drawCircle(
          p,
          7,
          Paint()
            ..color = AppCameraColors.onBackground.withValues(alpha: alpha),
        )
        ..drawCircle(p, 7, stroke);
    }
  }

  void _paintScanLine(Canvas canvas, Rect flat, double y, double sweep) {
    final alpha = math.min(1.0, math.min(sweep, 1 - sweep) * 10);
    if (alpha <= 0) return;
    const glow = 36.0;
    final trail = Rect.fromLTRB(flat.left, y - glow, flat.right, y);
    canvas
      ..drawRect(
        trail.intersect(flat),
        Paint()
          ..shader = ui.Gradient.linear(trail.bottomCenter, trail.topCenter, [
            AppCameraColors.detection.withValues(alpha: 0.35 * alpha),
            AppCameraColors.detection.withValues(alpha: 0),
          ]),
      )
      ..drawRect(
        Rect.fromLTRB(flat.left, y - 1.5, flat.right, y + 1.5),
        Paint()..color = AppCameraColors.detection.withValues(alpha: alpha),
      );
  }

  void _paintShrinking(Canvas canvas, Rect flat, double drop) {
    final aspect = paper.width / paper.height;
    final longSide = math.max(thumbnail.width, thumbnail.height);
    final target = Rect.fromCenter(
      center: thumbnail.center,
      width: aspect < 1 ? longSide * aspect : longSide,
      height: aspect < 1 ? longSide : longSide / aspect,
    );
    final rect = Rect.lerp(flat, target, shrink.transform(animation.value))!;
    final radius = BorderRadius.circular(AppRadii.s * drop);
    final path = AppShapes.of(radius).getOuterPath(rect);
    canvas
      ..drawShadow(path, AppCameraColors.handleShadow, 6 * drop, false)
      ..save()
      ..clipPath(path)
      ..drawImageRect(
        paper,
        Offset.zero & Size(paper.width.toDouble(), paper.height.toDouble()),
        rect,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
  }

  static Rect flatRect(Size size, double aspectRatio) {
    var height = size.height * _fill;
    var width = height * aspectRatio;
    if (width > size.width * _fill) {
      width = size.width * _fill;
      height = width / aspectRatio;
    }
    return Rect.fromCenter(
      center: size.center(Offset.zero),
      width: width,
      height: height,
    );
  }

  @override
  bool shouldRepaint(_ScanPainter oldDelegate) =>
      oldDelegate.animation != animation ||
      oldDelegate.photo != photo ||
      oldDelegate.paper != paper ||
      oldDelegate.quad != quad ||
      oldDelegate.turns != turns ||
      oldDelegate.thumbnail != thumbnail ||
      oldDelegate.frameAspectRatio != frameAspectRatio;
}
