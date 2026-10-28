import 'dart:ui';

import 'ink_models.dart';

/// 把 [strokes] 放进 [size] 大的画布：放得下（四周留 [margin]）就原样返回；放不下就等比缩小、
/// 平移到左上角（只缩小不放大，相对位置不变）。草稿纸里的笔迹带去「手写提问」页时用
/// （docs/product/features/tutor.md「当新题问」）：两处画布大小不一样，不处理的话落在画布外面的笔迹
/// 既看不见、也不会被导出去识别。
List<InkStroke> fitStrokesInto(
  List<InkStroke> strokes,
  Size size, {
  double margin = 16,
}) {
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
  if (left > right) return strokes;
  final room = Size(size.width - 2 * margin, size.height - 2 * margin);
  final inside =
      left >= margin &&
      top >= margin &&
      right <= size.width - margin &&
      bottom <= size.height - margin;
  if (inside || room.width <= 0 || room.height <= 0) return strokes;

  final width = right - left;
  final height = bottom - top;
  var scale = 1.0;
  if (width > room.width) scale = room.width / width;
  if (height * scale > room.height) scale = room.height / height;
  return [
    for (final stroke in strokes)
      InkStroke(
        id: stroke.id,
        color: stroke.color,
        width: stroke.width,
        brush: stroke.brush,
        points: [
          for (final p in stroke.points)
            InkPoint(
              (p.x - left) * scale + margin,
              (p.y - top) * scale + margin,
              p.pressure,
            ),
        ],
      ),
  ];
}
