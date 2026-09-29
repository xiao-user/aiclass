import 'package:flutter/foundation.dart';

/// 笔迹颜色用语义色号保存，绘制时再按当前主题取色，深色模式下笔迹依然清晰。
enum InkColor { primary, blue, red }

@immutable
class InkPoint {
  const InkPoint(this.x, this.y, this.pressure);

  final double x;
  final double y;

  /// 归一化压力 0～1；手指输入固定为 0.5。
  final double pressure;
}

/// 一笔笔迹。序列化时点坐标压平成 `[x, y, p, x, y, p, ...]`，体积约为对象数组的三分之一。
@immutable
class InkStroke {
  const InkStroke({
    required this.id,
    required this.points,
    required this.color,
    required this.width,
  });

  factory InkStroke.fromJson(Map<String, dynamic> json) {
    final flat = (json['p'] as List<dynamic>).cast<num>();
    return InkStroke(
      id: json['id'] as String,
      color: InkColor.values.byName(json['c'] as String),
      width: (json['w'] as num).toDouble(),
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'c': color.name,
    'w': width,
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

enum InkTool { pen, eraser }
