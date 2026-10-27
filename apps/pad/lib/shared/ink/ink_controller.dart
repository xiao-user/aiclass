import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../core/utils/ids.dart';
import 'ink_models.dart';

/// 手写画布的状态与编辑历史。
///
/// 画布组件（[InkCanvas]）只负责把指针事件转交过来和绘制；撤销、重做、橡皮、
/// 防误触都在这里实现。M2 换成原生低延迟组件时，保留这个控制器的接口即可。
class InkController extends ChangeNotifier {
  InkController({List<InkStroke> strokes = const []}) : _strokes = [...strokes];

  final List<InkStroke> _strokes;
  final List<_InkAction> _history = [];
  final List<_InkAction> _redo = [];

  List<InkPoint>? _activePoints;
  InkColor _activeColor = InkColor.primary;
  InkBrush _activeBrush = InkBrush.pen;
  int _revision = 0;

  /// 最近用过的写字笔触：切到橡皮再选笔色时，回到它（而不是总回到笔）。
  InkBrush _brush = InkBrush.pen;

  InkTool tool = InkTool.pen;
  InkColor color = InkColor.primary;

  /// 只接受笔输入（防手掌误触）。检测到笔之后自动开启，学生也可以手动关闭。
  bool stylusOnly = false;
  bool _stylusDetected = false;

  /// 笔迹确定性地发生变化时回调（用于自动保存）。
  VoidCallback? onCommitted;

  List<InkStroke> get strokes => List.unmodifiable(_strokes);

  /// 已提交笔迹的版本号，绘制层据此判断是否需要重绘。
  int get revision => _revision;
  bool get isEmpty => _strokes.isEmpty && _activePoints == null;
  bool get canUndo => _history.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get stylusDetected => _stylusDetected;

  /// 现在写字用的笔触：选着橡皮时是橡皮之前用的那支。
  InkBrush get brush => _brush;

  /// 现在写字用的基础粗细，由笔触决定。
  double get width => _brush.width;

  InkStroke? get activeStroke => _activePoints == null
      ? null
      : InkStroke(
          id: 'active',
          points: _activePoints!,
          color: _activeColor,
          width: _activeBrush.width,
          brush: _activeBrush,
        );

  bool accepts(PointerDeviceKind kind) {
    final isStylus =
        kind == PointerDeviceKind.stylus ||
        kind == PointerDeviceKind.invertedStylus;
    if (isStylus && !_stylusDetected) {
      _stylusDetected = true;
      stylusOnly = true;
      notifyListeners();
    }
    return isStylus || !stylusOnly;
  }

  void setStylusOnly(bool value) {
    stylusOnly = value;
    notifyListeners();
  }

  void selectTool(InkTool value) {
    tool = value;
    final brush = value.brush;
    if (brush != null) _brush = brush;
    notifyListeners();
  }

  /// 选笔色：正在用橡皮时回到上一支写字的笔（笔或铅笔）。
  void selectColor(InkColor value) {
    color = value;
    tool = _brush.tool;
    notifyListeners();
  }

  void begin(Offset position, double pressure, {bool invertedStylus = false}) {
    if (tool == InkTool.eraser || invertedStylus) {
      _eraseAt(position);
      return;
    }
    _activeColor = color;
    _activeBrush = _brush;
    _activePoints = [InkPoint(position.dx, position.dy, pressure)];
    notifyListeners();
  }

  void extend(Offset position, double pressure, {bool invertedStylus = false}) {
    if (tool == InkTool.eraser || invertedStylus) {
      _eraseAt(position);
      return;
    }
    final points = _activePoints;
    if (points == null) return;
    final last = points.last;
    // 丢弃距离过近的点，减少数据量又不影响观感
    if ((Offset(last.x, last.y) - position).distanceSquared < 1.0) return;
    points.add(InkPoint(position.dx, position.dy, pressure));
    notifyListeners();
  }

  void end() {
    final points = _activePoints;
    if (points == null) return;
    _activePoints = null;
    final stroke = InkStroke(
      id: newId(),
      points: List.unmodifiable(points),
      color: _activeColor,
      width: _activeBrush.width,
      brush: _activeBrush,
    );
    _apply(_AddStroke(stroke));
  }

  /// 原生画布写完了一笔：按当前的颜色和笔触记入笔迹，可以撤销（docs/tech/native-ink.md）。
  InkStroke commitStroke(String id, List<InkPoint> points) {
    final stroke = InkStroke(
      id: id,
      points: List.unmodifiable(points),
      color: color,
      width: _brush.width,
      brush: _brush,
    );
    _apply(_AddStroke(stroke));
    return stroke;
  }

  /// 橡皮经过这个位置：擦掉碰到的笔迹，可以撤销。原生画布的橡皮也走这里。
  void eraseAt(Offset position) => _eraseAt(position);

  /// 载入已保存的笔迹（不进入撤销历史，也不触发 [onCommitted]）。
  void load(List<InkStroke> strokes) {
    _strokes
      ..clear()
      ..addAll(strokes);
    _history.clear();
    _redo.clear();
    _revision++;
    notifyListeners();
  }

  void cancelActive() {
    if (_activePoints == null) return;
    _activePoints = null;
    notifyListeners();
  }

  void undo() {
    if (_history.isEmpty) return;
    final action = _history.removeLast();
    action.revert(_strokes);
    _redo.add(action);
    _changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    final action = _redo.removeLast();
    action.apply(_strokes);
    _history.add(action);
    _changed();
  }

  void clear() {
    if (_strokes.isEmpty) return;
    _apply(_ClearAll(List.of(_strokes)));
  }

  void _eraseAt(Offset position) {
    const radius = 12.0;
    final removed = <(int, InkStroke)>[];
    for (var i = _strokes.length - 1; i >= 0; i--) {
      final stroke = _strokes[i];
      final hit = stroke.points.any(
        (p) => (Offset(p.x, p.y) - position).distance <= radius + stroke.width,
      );
      if (hit) removed.add((i, stroke));
    }
    if (removed.isEmpty) return;
    _apply(_RemoveStrokes(removed.reversed.toList()));
  }

  void _apply(_InkAction action) {
    action.apply(_strokes);
    _history.add(action);
    _redo.clear();
    _changed();
  }

  void _changed() {
    _revision++;
    notifyListeners();
    onCommitted?.call();
  }

  List<Map<String, dynamic>> toJson() => [for (final s in _strokes) s.toJson()];

  static List<InkStroke> strokesFromJson(List<dynamic> json) => [
    for (final item in json.cast<Map<String, dynamic>>())
      InkStroke.fromJson(item),
  ];
}

sealed class _InkAction {
  void apply(List<InkStroke> strokes);
  void revert(List<InkStroke> strokes);
}

final class _AddStroke extends _InkAction {
  _AddStroke(this.stroke);

  final InkStroke stroke;

  @override
  void apply(List<InkStroke> strokes) => strokes.add(stroke);

  @override
  void revert(List<InkStroke> strokes) =>
      strokes.removeWhere((s) => s.id == stroke.id);
}

final class _RemoveStrokes extends _InkAction {
  /// (原下标, 笔迹)，按下标升序。
  _RemoveStrokes(this.removed);

  final List<(int, InkStroke)> removed;

  @override
  void apply(List<InkStroke> strokes) {
    final ids = {for (final (_, s) in removed) s.id};
    strokes.removeWhere((s) => ids.contains(s.id));
  }

  @override
  void revert(List<InkStroke> strokes) {
    for (final (index, stroke) in removed) {
      strokes.insert(index.clamp(0, strokes.length), stroke);
    }
  }
}

final class _ClearAll extends _InkAction {
  _ClearAll(this.previous);

  final List<InkStroke> previous;

  @override
  void apply(List<InkStroke> strokes) => strokes.clear();

  @override
  void revert(List<InkStroke> strokes) => strokes
    ..clear()
    ..addAll(previous);
}
