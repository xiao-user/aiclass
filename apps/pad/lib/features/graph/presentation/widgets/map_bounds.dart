import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';

/// 地图画布平移、缩放的范围：矩阵的平移被夹在这个范围里，缩放不动。
///
/// 不用 `InteractiveViewer` 自带的边界（`boundaryMargin`）：它在"视口比边界还大"时会把这个方向的平移
/// 强行设成 0——横屏刚适配好时地图比窗口窄、居中，正是这种情形，第一下轻轻拖动或缩放，地图就弹到左上角。
/// 所以画布把 `boundaryMargin` 设成无限（等于不限制），范围由这里管：监听 [transform]，每次变化后把平移夹回来。
///
/// 每个方向上，设地图（画布坐标）长 C、视口长 V、缩放 s、地图四周各留的空白 m = [margin]：
/// - 地图（连空白）比视口大：视口不越过地图的空白，平移 ∈ [V − C·s − m·s, m·s]；
/// - 地图（连空白）比视口小：整张地图（连空白）不拖出视口，平移 ∈ [m·s, V − C·s − m·s]。
///
/// 两种情形在两者相等时首尾相接（范围收成一个点），适配好的居中位置 (V − C·s) / 2 总在范围里（正是两端的中点），
/// 所以第一下拖动或缩放不会让地图跳位置。
///
/// 详情面板叠在画布右边时（[obscuredRight] > 0），横向往左多放行这么宽，右边的节点才带得出面板底下；
/// 面板收起后由 [MapReveal.settle] 把画布平滑带回范围里（不会等到下一次手势才突然跳回去）。
class MapBounds {
  MapBounds({required this.transform}) {
    transform.addListener(_apply);
  }

  final TransformationController transform;

  /// 地图自己的大小（画布坐标）。
  Size content = Size.zero;

  /// 视口的大小。
  Size viewport = Size.zero;

  /// 右边被前层的详情面板盖住的宽度。
  double obscuredRight = 0;

  /// 地图四周各留的空白（画布坐标，随缩放）。
  static const margin = AppSizes.graphPanMargin;

  bool _applying = false;
  bool _bypass = false;

  /// 缩放是 [scale]、平移是 [offset] 时，夹进范围里的平移。
  Offset clampOffset(Offset offset, double scale) {
    if (content.isEmpty || viewport.isEmpty || !(scale > 0)) return offset;
    return Offset(
      _clampAxis(
        offset.dx,
        view: viewport.width,
        size: content.width * scale,
        edge: margin * scale,
        slack: obscuredRight,
      ),
      _clampAxis(
        offset.dy,
        view: viewport.height,
        size: content.height * scale,
        edge: margin * scale,
        slack: 0,
      ),
    );
  }

  static double _clampAxis(
    double value, {
    required double view,
    required double size,
    required double edge,
    required double slack,
  }) {
    // 地图（连空白）的起点贴着视口起点、终点贴着视口终点时的平移；谁小谁是下限
    final atStart = edge;
    final atEnd = view - size - edge;
    final low = math.min(atStart, atEnd) - slack;
    final high = math.max(atStart, atEnd);
    return value.clamp(low, high).toDouble();
  }

  /// 写入 [value]，这一次不夹范围：从范围外走回范围里的动画，途中的每一帧都不能被夹回去。
  void setUnclamped(Matrix4 value) {
    _bypass = true;
    try {
      transform.value = value;
    } finally {
      _bypass = false;
    }
  }

  void _apply() {
    if (_applying || _bypass) return;
    final matrix = transform.value;
    // 只有平移和等比缩放：缩放取 x 轴那一列（`getMaxScaleOnAxis` 把 z 轴也算进去，缩小时会得到 1）
    final scale = matrix.storage[0];
    final now = Offset(matrix.storage[12], matrix.storage[13]);
    final next = clampOffset(now, scale);
    if (next == now) return;
    _applying = true;
    try {
      transform.value = matrix.clone()
        ..setTranslationRaw(next.dx, next.dy, matrix.storage[14]);
    } finally {
      _applying = false;
    }
  }

  void dispose() => transform.removeListener(_apply);
}
