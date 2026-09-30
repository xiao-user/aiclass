import 'package:flutter/foundation.dart';

/// 一笔笔迹。
///
/// [points] 压平存放：`[x, y, 压力, x, y, 压力, …]`。坐标是画布内的逻辑像素，压力 0～1
/// （手指输入没有压力，原生侧按 0.5 上报）。[color] 是 ARGB 整数，[width] 是笔的基础粗细，
/// 实际粗细 = width × (0.6 + 0.8 × 压力)，与 Flutter 版画布的公式一致。
@immutable
class InkStrokeData {
  const InkStrokeData({
    required this.id,
    required this.color,
    required this.width,
    required this.points,
  });

  factory InkStrokeData.fromMap(Map<Object?, Object?> map) => InkStrokeData(
    id: map['id']! as String,
    color: (map['color']! as num).toInt(),
    width: (map['width']! as num).toDouble(),
    points: _toFloat64List(map['points']),
  );

  final String id;
  final int color;
  final double width;
  final Float64List points;

  int get pointCount => points.length ~/ 3;

  Map<String, Object> toMap() => {
    'id': id,
    'color': color,
    'width': width,
    'points': points,
  };

  static Float64List _toFloat64List(Object? value) => switch (value) {
    final Float64List list => list,
    final List<Object?> list => Float64List.fromList([
      for (final v in list) (v! as num).toDouble(),
    ]),
    _ => Float64List(0),
  };
}
