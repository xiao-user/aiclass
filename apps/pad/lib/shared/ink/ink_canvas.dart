import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import 'ink_controller.dart';
import 'ink_models.dart';

/// 手写画布（草稿纸、手写提问）。
///
/// M1 用 Flutter 绘制，延迟目标 < 50 ms。已提交的笔迹与正在书写的一笔分两层绘制，
/// 书写时只重绘当前这一笔。M2 计划替换为原生组件（PencilKit / Jetpack Ink / 鸿蒙 Pen Kit）。
class InkCanvas extends StatefulWidget {
  const InkCanvas({
    super.key,
    required this.controller,
    this.showGrid = true,
    this.showPaper = true,
  });

  /// 草稿纸网格的间距（原生画布下面的网格也用它）。
  static const gridStep = 32.0;

  final InkController controller;
  final bool showGrid;

  /// 是否在画布下面铺一层不透明的纸。false 时只画网格和笔迹，底色由外面的容器给
  /// （半透明的草稿纸弹层）。
  final bool showPaper;

  /// 把笔迹渲染成识别用的图：白底 + 高对比的黑蓝红笔迹，与当前主题无关
  /// （深色主题下也要白底黑字，识别才准）。
  static Future<ui.Image> renderForRecognition(
    List<InkStroke> strokes, {
    required Size size,
  }) => renderImage(strokes, size: size, palette: InkPalette.recognition);

  /// 把笔迹渲染成 PNG。
  static Future<ui.Image> renderImage(
    List<InkStroke> strokes, {
    required Size size,
    required InkPalette palette,
    Color background = const Color(0xFFFFFFFF),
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

/// 笔迹颜色随主题变化。
class InkPalette {
  const InkPalette({
    required this.primary,
    required this.blue,
    required this.red,
  });

  factory InkPalette.of(BuildContext context) {
    final colors = context.appColors;
    return InkPalette(
      primary: colors.inkBlack,
      blue: colors.inkBlue,
      red: colors.inkRed,
    );
  }

  /// 导出给识别用的固定配色，不随主题变化。
  static const recognition = InkPalette(
    primary: Color(0xFF000000),
    blue: Color(0xFF1F4FD0),
    red: Color(0xFFC62828),
  );

  final Color primary;
  final Color blue;
  final Color red;

  Color resolve(InkColor color) => switch (color) {
    InkColor.primary => primary,
    InkColor.blue => blue,
    InkColor.red => red,
  };
}

void _paintStroke(Canvas canvas, InkStroke stroke, InkPalette palette) {
  final paint = Paint()
    ..color = palette.resolve(stroke.color)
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
