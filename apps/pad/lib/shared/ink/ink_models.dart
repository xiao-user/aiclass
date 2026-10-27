import 'package:flutter/foundation.dart';

/// 笔迹颜色用语义色号保存，绘制时再按当前主题取色，深色模式下笔迹依然清晰。
enum InkColor { primary, blue, red }

/// 笔迹的笔触（docs/product/features/tutor.md「手写工具托盘」）：每一笔记着自己是用什么写的，
/// 撤销、重做、换主题、重新载入以后样子不变。
///
/// 铅笔只是笔迹样式，不是原生的新笔刷：用实色（不用透明度）、细一点、颜色向纸色靠近一些，
/// 所以下发给原生画布的仍是颜色 + 粗细，通道协议不变（docs/tech/native-ink.md）。
enum InkBrush {
  /// 笔：实色，压力控制粗细。
  pen(width: 3, softness: 0),

  /// 铅笔：细一点、浅一点，用来画辅助线、打草稿。
  pencil(width: 2, softness: 0.22);

  const InkBrush({required this.width, required this.softness});

  /// 基础粗细（dp）；实际粗细 = width × (0.6 + 0.8 × 压力)。
  final double width;

  /// 颜色向纸色靠近多少：0 是原色。
  final double softness;

  /// 选这种笔触时托盘里亮起的工具。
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
    this.brush = InkBrush.pen,
  });

  factory InkStroke.fromJson(Map<String, dynamic> json) {
    final flat = (json['p'] as List<dynamic>).cast<num>();
    return InkStroke(
      id: json['id'] as String,
      color: InkColor.values.byName(json['c'] as String),
      width: (json['w'] as num).toDouble(),
      // 缺省（旧存档）或不认识的笔触（以后新增的）都按笔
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
    // 只有铅笔才写这个字段：笔的存档和以前一模一样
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

/// 托盘里的三件工具：笔、铅笔、橡皮。
enum InkTool {
  pen,
  pencil,
  eraser;

  /// 这件工具写出来的笔触；橡皮不写字，为空。
  InkBrush? get brush => switch (this) {
    InkTool.pen => InkBrush.pen,
    InkTool.pencil => InkBrush.pencil,
    InkTool.eraser => null,
  };
}
