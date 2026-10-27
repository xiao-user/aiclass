import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:native_ink/native_ink.dart';

import '../../design_system/design_system.dart';
import 'ink_canvas.dart';
import 'ink_controller.dart';
import 'ink_models.dart';

/// 原生低延迟手写画布（docs/tech/native-ink.md）。
///
/// 笔迹数据、撤销重做、橡皮命中仍然由 [InkController] 管理；这里把两边同步起来：
/// - 原生写完一笔 → 记入控制器
/// - 控制器里的笔迹变了（撤销、重做、橡皮、清空、载入）→ 同步到原生画布
/// - 工具、颜色、粗细、只用笔书写 → 同步到原生画布
///
/// 纸张颜色和网格由 Flutter 画在原生画布下面（原生画布背景透明）。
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

  /// 是否在画布下面铺一层不透明的纸。false 时只画网格，底色由外面的容器给
  /// （半透明的草稿纸弹层）；笔迹是原生视图，永远在底色和下面的内容上面。
  final bool showPaper;

  /// 原生画布出错（创建失败、命令执行失败），只回调一次。使用方应改用 Flutter 版画布。
  final ValueChanged<Object>? onError;

  @override
  State<NativeInkCanvas> createState() => _NativeInkCanvasState();
}

class _NativeInkCanvasState extends State<NativeInkCanvas> {
  late final NativeInkController _native = NativeInkController(
    onStrokeFinished: _onStrokeFinished,
    onEraseAt: (position) => widget.controller.eraseAt(position),
    // 与 Flutter 版一致：第一次检测到笔，自动开启"只用笔书写"
    onStylusDetected: () => widget.controller.accepts(PointerDeviceKind.stylus),
    onError: _onError,
  );
  bool _failed = false;

  /// 原生画布上现有的笔迹 ID。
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
      // 第一次显示，或深浅色主题切换：按新配色重新下发全部笔迹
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
      // 撤销清空、撤销橡皮等：笔迹要回到原来的顺序，整体重新下发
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
