import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import 'ink_controller.dart';
import 'ink_models.dart';

class InkCanvas extends StatefulWidget {
  const InkCanvas({
    super.key,
    required this.controller,
    this.showGrid = true,
    this.showPaper = true,
  });

  static const gridStep = 32.0;

  final InkController controller;
  final bool showGrid;

  final bool showPaper;

  static Future<ui.Image> renderForRecognition(
    List<InkStroke> strokes, {
    required Size size,
  }) => renderImage(strokes, size: size, palette: InkPalette.recognition);

  static Future<ui.Image?> renderForReading(List<InkStroke> strokes) async {
    final frame = InkReadingFrame.of(strokes);
    if (frame == null) return null;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(frame.scale)
      ..translate(-frame.rect.left, -frame.rect.top)
      ..drawRect(frame.rect, Paint()..color = AppInkExportColors.paper);
    for (final stroke in strokes) {
      _paintStroke(canvas, stroke, InkPalette.recognition);
    }
    return recorder.endRecording().toImage(
      frame.pixels.width,
      frame.pixels.height,
    );
  }

  static Future<ui.Image> renderImage(
    List<InkStroke> strokes, {
    required Size size,
    required InkPalette palette,
    Color background = AppInkExportColors.paper,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    for (final stroke in strokes) {
      _paintStroke(canvas, stroke, palette);
    }
    return recorder.endRecording().toImage(
      size.width.ceil(),
      size.height.ceil(),
    );
  }

  @override
  State<InkCanvas> createState() => _InkCanvasState();
}

class _InkCanvasState extends State<InkCanvas> {
  int? _activePointer;

  InkController get _controller => widget.controller;

  static double _pressureOf(PointerEvent event) {
    if (event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return 0.5;
    }
    final range = event.pressureMax - event.pressureMin;
    if (range <= 0) return 0.5;
    return ((event.pressure - event.pressureMin) / range).clamp(0.0, 1.0);
  }

  void _onDown(PointerDownEvent event) {
    if (_activePointer != null || !_controller.accepts(event.kind)) return;
    _activePointer = event.pointer;
    _controller.begin(
      event.localPosition,
      _pressureOf(event),
      invertedStylus: event.kind == PointerDeviceKind.invertedStylus,
    );
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    _controller.extend(
      event.localPosition,
      _pressureOf(event),
      invertedStylus: event.kind == PointerDeviceKind.invertedStylus,
    );
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _controller.end();
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    _controller.cancelActive();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final palette = InkPalette.of(context);
    final canvas = Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: _onUp,
      onPointerCancel: _onCancel,
      child: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => RepaintBoundary(
          child: CustomPaint(
            painter: _CommittedPainter(
              strokes: _controller.strokes,
              revision: _controller.revision,
              palette: palette,
              gridColor: widget.showGrid ? colors.paperLine : null,
            ),
            foregroundPainter: _ActivePainter(
              controller: _controller,
              palette: palette,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    return widget.showPaper
        ? ColoredBox(color: colors.paper, child: canvas)
        : canvas;
  }
}

class InkThumbnail extends StatelessWidget {
  const InkThumbnail({super.key, required this.strokes, this.maxHeight = 280});

  final List<InkStroke> strokes;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final frame = InkReadingFrame.of(strokes);
    if (frame == null) return const SizedBox.shrink();
    final palette = InkPalette.of(context);
    final paper = context.appColors.paper;
    return LayoutBuilder(
      builder: (context, constraints) {
        final natural = frame.rect.size;
        var scale = 1.0;
        if (constraints.hasBoundedWidth &&
            natural.width > constraints.maxWidth) {
          scale = constraints.maxWidth / natural.width;
        }
        if (natural.height * scale > maxHeight) {
          scale = maxHeight / natural.height;
        }
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: ClipRSuperellipse(
            borderRadius: AppRadii.image,
            child: ColoredBox(
              color: paper,
              child: CustomPaint(
                size: natural * scale,
                painter: _ThumbnailPainter(
                  strokes: strokes,
                  rect: frame.rect,
                  scale: scale,
                  palette: palette,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ThumbnailPainter extends CustomPainter {
  _ThumbnailPainter({
    required this.strokes,
    required this.rect,
    required this.scale,
    required this.palette,
  });

  final List<InkStroke> strokes;
  final Rect rect;
  final double scale;
  final InkPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(scale)
      ..translate(-rect.left, -rect.top);
    for (final stroke in strokes) {
      _paintStroke(canvas, stroke, palette);
    }
  }

  @override
  bool shouldRepaint(_ThumbnailPainter old) =>
      !identical(old.strokes, strokes) ||
      old.rect != rect ||
      old.scale != scale ||
      old.palette.primary != palette.primary ||
      old.palette.paper != palette.paper;
}

@immutable
class InkReadingFrame {
  const InkReadingFrame(this.rect, this.scale);

  static const padding = 24.0;

  static const minSize = Size(160, 96);

  static const targetLongEdge = 1200.0;
  static const maxScale = 3.0;
  static const maxLongEdge = 1600.0;

  final Rect rect;

  final double scale;

  ({int width, int height}) get pixels => (
    width: (rect.width * scale).ceil(),
    height: (rect.height * scale).ceil(),
  );

  static InkReadingFrame? of(List<InkStroke> strokes) {
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final stroke in strokes) {
      for (final p in stroke.points) {
        if (p.x < left) left = p.x;
        if (p.x > right) right = p.x;
        if (p.y < top) top = p.y;
        if (p.y > bottom) bottom = p.y;
      }
    }
    if (left > right) return null;
    final ink = Rect.fromLTRB(left, top, right, bottom).inflate(padding);
    final width = ink.width < minSize.width ? minSize.width : ink.width;
    final height = ink.height < minSize.height ? minSize.height : ink.height;
    final rect = Rect.fromCenter(
      center: ink.center,
      width: width,
      height: height,
    );
    final longEdge = width > height ? width : height;
    var scale = (targetLongEdge / longEdge).clamp(1.0, maxScale);
    if (longEdge * scale > maxLongEdge) scale = maxLongEdge / longEdge;
    return InkReadingFrame(rect, scale);
  }
}

class InkPalette {
  const InkPalette({
    required this.primary,
    required this.blue,
    required this.red,
    required this.paper,
    this.softensBrushes = true,
  });

  factory InkPalette.of(BuildContext context) {
    final colors = context.appColors;
    return InkPalette(
      primary: colors.inkBlack,
      blue: colors.inkBlue,
      red: colors.inkRed,
      paper: colors.paper,
    );
  }

  static const recognition = InkPalette(
    primary: AppInkExportColors.black,
    blue: AppInkExportColors.blue,
    red: AppInkExportColors.red,
    paper: AppInkExportColors.paper,
    softensBrushes: false,
  );

  final Color primary;
  final Color blue;
  final Color red;

  final Color paper;

  final bool softensBrushes;

  Color resolve(InkColor color, [InkBrush brush = InkBrush.pen]) {
    final base = switch (color) {
      InkColor.primary => primary,
      InkColor.blue => blue,
      InkColor.red => red,
    };
    final softness = softensBrushes ? brush.softness : 0.0;
    return softness == 0 ? base : Color.lerp(base, paper, softness)!;
  }
}

void _paintStroke(Canvas canvas, InkStroke stroke, InkPalette palette) {
  final paint = Paint()
    ..color = palette.resolve(stroke.color, stroke.brush)
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;
  final points = stroke.points;
  if (points.isEmpty) return;
  if (points.length == 1) {
    final p = points.first;
    canvas.drawCircle(
      Offset(p.x, p.y),
      stroke.width * (0.6 + p.pressure * 0.8) / 2,
      paint..style = PaintingStyle.fill,
    );
    return;
  }
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    final pressure = (a.pressure + b.pressure) / 2;
    paint.strokeWidth = stroke.width * (0.6 + pressure * 0.8);
    canvas.drawLine(Offset(a.x, a.y), Offset(b.x, b.y), paint);
  }
}

class _CommittedPainter extends CustomPainter {
  _CommittedPainter({
    required this.strokes,
    required this.revision,
    required this.palette,
    required this.gridColor,
  });

  final List<InkStroke> strokes;
  final int revision;
  final InkPalette palette;
  final Color? gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = gridColor;
    if (grid != null) {
      const step = InkCanvas.gridStep;
      final linePaint = Paint()
        ..color = grid
        ..strokeWidth = 1;
      for (var y = step; y < size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
      }
      for (var x = step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
      }
    }
    for (final stroke in strokes) {
      _paintStroke(canvas, stroke, palette);
    }
  }

  @override
  bool shouldRepaint(_CommittedPainter old) =>
      old.revision != revision ||
      old.gridColor != gridColor ||
      old.palette.primary != palette.primary;
}

class _ActivePainter extends CustomPainter {
  _ActivePainter({required this.controller, required this.palette})
    : super(repaint: controller);

  final InkController controller;
  final InkPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = controller.activeStroke;
    if (stroke != null) _paintStroke(canvas, stroke, palette);
  }

  @override
  bool shouldRepaint(_ActivePainter old) => false;
}
