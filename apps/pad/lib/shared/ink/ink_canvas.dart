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

  /// 把草稿渲染成「读字」用的图：只取有笔迹的那一块（[InkReadingFrame]），白底，
  /// 配色同 [renderForRecognition]；没有笔迹时为空。草稿纸识别用（docs/product/features/tutor.md）。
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

  /// 把笔迹渲染成 PNG。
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

/// 只读的笔迹缩略图：纸色底 + 当前主题的墨色，只取有笔迹的那一块（[InkReadingFrame]），
/// 等比缩小到放进 [maxHeight] 和可用宽度，**不放大**（只写了一行的草稿就按原来的大小）。
/// 错题详情、复习里的「你当时的草稿」用（docs/product/features/mistakes.md「当时的草稿」）。没有笔迹时什么都不画。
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
        // 大小就是画出来的那块（不随父级撑满），靠左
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

/// 交给识别读字的那一块：所有笔点的外接矩形四周留一点边，以及渲染时的放大倍数。
///
/// 只要字，不要整张画布的空白：图小了识别更快更准。笔迹小时放大（最多 3 倍），
/// 整块太大时缩小到长边不超过 [maxLongEdge] 像素，结果在网关圈选转写的大小上限以内
/// （解码后 ≤ 2 MB、≤ 4 百万像素，docs/tech/ai-protocol.md）。
@immutable
class InkReadingFrame {
  const InkReadingFrame(this.rect, this.scale);

  /// 笔迹四周留的边（画布坐标，dp）。
  static const padding = 24.0;

  /// 太小的一块（只写了个 `x=2`）也撑到这么大，免得图只有一条缝。
  static const minSize = Size(160, 96);

  /// 放大到长边大约这么多像素最好读；小字最多放大 3 倍。
  static const targetLongEdge = 1200.0;
  static const maxScale = 3.0;
  static const maxLongEdge = 1600.0;

  /// 在画布坐标里要渲染的矩形。
  final Rect rect;

  /// 画布坐标到像素的倍数。
  final double scale;

  /// 渲染出的图的像素大小。
  ({int width, int height}) get pixels => (
    width: (rect.width * scale).ceil(),
    height: (rect.height * scale).ceil(),
  );

  /// 没有笔点时为空。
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

/// 笔迹颜色随主题变化。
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

  /// 导出给识别用的固定配色，不随主题变化；铅笔和笔一样深（识别要高对比）。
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

  /// 纸色：铅笔的颜色向它靠近（[InkBrush.softness]）。
  final Color paper;

  /// 铅笔是否比笔浅。导出识别图时关掉。
  final bool softensBrushes;

  /// [color] 在 [brush] 下的实色：笔是原色，铅笔向纸色靠近 [InkBrush.softness]。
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
