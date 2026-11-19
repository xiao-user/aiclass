import 'package:flutter/foundation.dart';

enum InkColor { primary, blue, red }

enum InkBrush {
  pen(width: 3, softness: 0),

  pencil(width: 2, softness: 0.22);

  const InkBrush({required this.width, required this.softness});

  final double width;

  final double softness;

  InkTool get tool => switch (this) {
    InkBrush.pen => InkTool.pen,
    InkBrush.pencil => InkTool.pencil,
  };
}

@immutable
class InkPoint {
  const InkPoint(this.x, this.y, this.pressure);

  final double x;
  final double y;

  final double pressure;
}

@immutable
class InkStroke {
  const InkStroke({
    required this.id,
    required this.points,
    required this.color,
    required this.width,
    this.brush = InkBrush.pen,
  });

  factory InkStroke.fromJson(Map<String, dynamic> json) {
    final flat = (json['p'] as List<dynamic>).cast<num>();
    return InkStroke(
      id: json['id'] as String,
      color: InkColor.values.byName(json['c'] as String),
      width: (json['w'] as num).toDouble(),
      brush: InkBrush.values.asNameMap()[json['b']] ?? InkBrush.pen,
      points: [
        for (var i = 0; i + 2 < flat.length; i += 3)
          InkPoint(
            flat[i].toDouble(),
            flat[i + 1].toDouble(),
            flat[i + 2].toDouble(),
          ),
      ],
    );
  }

  final String id;
  final List<InkPoint> points;
  final InkColor color;
  final double width;
  final InkBrush brush;

  Map<String, dynamic> toJson() => {
    'id': id,
    'c': color.name,
    'w': width,
    if (brush != InkBrush.pen) 'b': brush.name,
    'p': [
      for (final pt in points) ...[
        _round(pt.x),
        _round(pt.y),
        _round(pt.pressure),
      ],
    ],
  };

  static double _round(double v) => (v * 10).roundToDouble() / 10;
}

enum InkTool {
  pen,
  pencil,
  eraser;

  InkBrush? get brush => switch (this) {
    InkTool.pen => InkBrush.pen,
    InkTool.pencil => InkBrush.pencil,
    InkTool.eraser => null,
  };
}
