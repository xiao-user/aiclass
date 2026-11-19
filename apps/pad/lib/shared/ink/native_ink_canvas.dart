import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:native_ink/native_ink.dart';

import '../../design_system/design_system.dart';
import 'ink_canvas.dart';
import 'ink_controller.dart';
import 'ink_models.dart';

class NativeInkCanvas extends StatefulWidget {
  const NativeInkCanvas({
    super.key,
    required this.controller,
    this.showGrid = true,
    this.showPaper = true,
    this.onError,
  });

  final InkController controller;
  final bool showGrid;

  final bool showPaper;

  final ValueChanged<Object>? onError;

  @override
  State<NativeInkCanvas> createState() => _NativeInkCanvasState();
}

class _NativeInkCanvasState extends State<NativeInkCanvas> {
  late final NativeInkController _native = NativeInkController(
    onStrokeFinished: _onStrokeFinished,
    onEraseAt: (position) => widget.controller.eraseAt(position),
    onStylusDetected: () => widget.controller.accepts(PointerDeviceKind.stylus),
    onError: _onError,
  );
  bool _failed = false;

  final Set<String> _onCanvas = {};
  InkPalette? _palette;
  InkTool? _tool;
  InkColor? _color;
  double? _width;
  bool? _stylusOnly;

  InkController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final palette = InkPalette.of(context);
    final changed =
        _palette == null ||
        _palette!.primary != palette.primary ||
        _palette!.blue != palette.blue ||
        _palette!.red != palette.red ||
        _palette!.paper != palette.paper;
    if (changed) {
      _palette = palette;
      _pushAll();
      _syncTool(force: true);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_sync);
    super.dispose();
  }

  void _onError(Object error) {
    if (_failed || !mounted) return;
    _failed = true;
    widget.onError?.call(error);
  }

  void _onStrokeFinished(InkStrokeData data) {
    _onCanvas.add(data.id);
    final p = data.points;
    _controller.commitStroke(data.id, [
      for (var i = 0; i + 2 < p.length; i += 3)
        InkPoint(p[i], p[i + 1], p[i + 2]),
    ]);
  }

  void _sync() {
    _syncTool();
    final strokes = _controller.strokes;
    final ids = {for (final s in strokes) s.id};
    final removed = _onCanvas.where((id) => !ids.contains(id)).toList();
    final added = strokes.where((s) => !_onCanvas.contains(s.id)).toList();
    if (removed.isEmpty && added.isEmpty) return;
    if (added.isEmpty) {
      unawaited(_native.removeStrokes(removed));
      _onCanvas.removeAll(removed);
    } else if (removed.isEmpty &&
        added.length == 1 &&
        identical(added.single, strokes.last)) {
      unawaited(_native.addStroke(_toData(added.single)));
      _onCanvas.add(added.single.id);
    } else {
      _pushAll();
    }
  }

  void _pushAll() {
    final strokes = _controller.strokes;
    unawaited(_native.setStrokes([for (final s in strokes) _toData(s)]));
    _onCanvas
      ..clear()
      ..addAll(strokes.map((s) => s.id));
  }

  void _syncTool({bool force = false}) {
    final c = _controller;
    final palette = _palette;
    if (palette == null) return;
    if (force || c.tool != _tool || c.color != _color || c.width != _width) {
      _tool = c.tool;
      _color = c.color;
      _width = c.width;
      unawaited(
        c.tool == InkTool.eraser
            ? _native.setEraser()
            : _native.setPen(
                color: palette.resolve(c.color, c.brush),
                width: c.width,
              ),
      );
    }
    if (force || c.stylusOnly != _stylusOnly) {
      _stylusOnly = c.stylusOnly;
      unawaited(_native.setStylusOnly(c.stylusOnly));
    }
  }

  InkStrokeData _toData(InkStroke stroke) => InkStrokeData(
    id: stroke.id,
    color: _palette!.resolve(stroke.color, stroke.brush).toARGB32(),
    width: stroke.width,
    points: Float64List.fromList([
      for (final p in stroke.points) ...[p.x, p.y, p.pressure],
    ]),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final canvas = Stack(
      fit: StackFit.expand,
      children: [
        if (widget.showGrid)
          CustomPaint(painter: _GridPainter(colors.paperLine)),
        NativeInkView(controller: _native),
      ],
    );
    return widget.showPaper
        ? ColoredBox(color: colors.paper, child: canvas)
        : canvas;
  }
}

class _GridPainter extends CustomPainter {
  const _GridPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const step = InkCanvas.gridStep;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.color != color;
}
