import 'package:flutter/foundation.dart';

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
