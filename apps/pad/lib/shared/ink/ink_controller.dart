import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../core/utils/ids.dart';
import 'ink_models.dart';

class InkController extends ChangeNotifier {
  InkController({List<InkStroke> strokes = const []}) : _strokes = [...strokes];

  final List<InkStroke> _strokes;
  final List<_InkAction> _history = [];
  final List<_InkAction> _redo = [];

  List<InkPoint>? _activePoints;
  InkColor _activeColor = InkColor.primary;
  InkBrush _activeBrush = InkBrush.pen;
  int _revision = 0;

  InkBrush _brush = InkBrush.pen;

  InkTool tool = InkTool.pen;
  InkColor color = InkColor.primary;

  bool stylusOnly = false;
  bool _stylusDetected = false;

  VoidCallback? onCommitted;

  List<InkStroke> get strokes => List.unmodifiable(_strokes);

  int get revision => _revision;
  bool get isEmpty => _strokes.isEmpty && _activePoints == null;
  bool get canUndo => _history.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get stylusDetected => _stylusDetected;

  InkBrush get brush => _brush;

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

  void eraseAt(Offset position) => _eraseAt(position);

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
