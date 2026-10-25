import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import 'map_bounds.dart';

/// 把视口里的 [node]（视口坐标）带进 [visible] 需要平移多少；已经完全在里面就是 [Offset.zero]。
///
/// 节点比可见区域还大（画布放大了很多，或者是一章下面的所有细则）时放不下整个，改成让它的起点
/// （左上角）对准可见区域的起点：起点一定看得见，剩下的拖动去看。居中会把它的头尾都切掉，
/// 常常正好停在一块没有节点的空白上。
Offset revealShift(Rect node, Rect visible) {
  double axis(double nodeStart, double nodeEnd, double from, double to) {
    if (nodeEnd - nodeStart > to - from) return from - nodeStart;
    if (nodeStart < from) return from - nodeStart;
    if (nodeEnd > to) return to - nodeEnd;
    return 0;
  }

  return Offset(
    axis(node.left, node.right, visible.left, visible.right),
    axis(node.top, node.bottom, visible.top, visible.bottom),
  );
}

/// 缩放是 [scale] 时，把 [region]（画布坐标）放进 [visible]（视口坐标）需要的平移（矩阵里的 dx、dy）。
///
/// 放得下的方向居中；放不下的方向让 [region] 的起点对准 [visible] 的起点。[keep]（画布坐标）是一定要看得见的小块
/// （补学链的起点）：放不下时先起点对齐，再把 [keep] 带进来。
Offset fitOffset({
  required Rect region,
  required Rect visible,
  required double scale,
  Rect? keep,
}) {
  double axis(
    double start,
    double end,
    double from,
    double to,
    double? keepStart,
    double? keepEnd,
  ) {
    if ((end - start) * scale <= to - from) {
      return (from + to) / 2 - (start + end) / 2 * scale;
    }
    var offset = from - start * scale;
    if (keepStart != null && keepEnd != null) {
      // 起点对齐之后 keep 的终点超出了：往回带，但不能把 keep 的起点带出去
      final overshoot = offset + keepEnd * scale - to;
      if (overshoot > 0) {
        offset = math.max(offset - overshoot, from - keepStart * scale);
      }
    }
    return offset;
  }

  return Offset(
    axis(
      region.left,
      region.right,
      visible.left,
      visible.right,
      keep?.left,
      keep?.right,
    ),
    axis(
      region.top,
      region.bottom,
      visible.top,
      visible.bottom,
      keep?.top,
      keep?.bottom,
    ),
  );
}

/// 刚好放下 [region] 的缩放（夹在 [minScale]～[maxScale]）：[visible] 的宽高除以 [region] 的宽高，取小的。
double fitScale({
  required Rect region,
  required Size visible,
  required double minScale,
  required double maxScale,
}) {
  if (region.isEmpty || visible.isEmpty) return maxScale;
  return math
      .min(visible.width / region.width, visible.height / region.height)
      .clamp(minScale, maxScale)
      .toDouble();
}

/// 选中的节点被前层的详情面板盖住（或本来就在视口外）时，把画布平移到它露出来。
///
/// 画布是 `InteractiveViewer`，位置由 [TransformationController] 的矩阵决定；[reveal] 只改平移，不动缩放。
/// 平移的动画用 [AppMotion.normal]（尊重"减少动态效果"）；手指一碰画布就该 [cancel]，不和手势抢。
/// 「找卡点」要把整条补学链放进视野，用 [fit]：缩放和平移一起走。
///
/// 带了 [bounds] 时：目标位置先夹进范围里（平移不会把地图带出范围），动画的每一帧由 [bounds] 写入（不被范围夹回去）；
/// 详情面板收起、多放行的那一段没了，[settle] 把画布平滑带回范围里。
class MapReveal {
  MapReveal({
    required TickerProvider vsync,
    required this.transform,
    this.bounds,
  }) : _controller = AnimationController(vsync: vsync);

  final TransformationController transform;
  final MapBounds? bounds;
  final AnimationController _controller;
  VoidCallback? _tick;

  /// 在 [node]（画布坐标）落在视口的 [visible] 区域里之前，平移画布。
  void reveal({
    required Rect node,
    required Rect visible,
    required Duration duration,
  }) {
    _stop();
    final matrix = transform.value;
    // 只有平移和等比缩放：缩放取 x 轴那一列（`getMaxScaleOnAxis` 把 z 轴也算进去，缩小时会得到 1）
    final scale = matrix.storage[0];
    final dx = matrix.storage[12];
    final dy = matrix.storage[13];
    final shown = Rect.fromLTWH(
      dx + node.left * scale,
      dy + node.top * scale,
      node.width * scale,
      node.height * scale,
    );
    final shift = revealShift(shown, visible);
    if (shift.distanceSquared < 0.25) return;
    _moveTo(Offset(dx + shift.dx, dy + shift.dy), scale, duration);
  }

  /// 缩放并平移，让 [region]（画布坐标）落在视口的 [visible] 区域里；[keep] 一定要看得见（见 [fitOffset]）。
  /// 缩放夹在 [minScale]～[maxScale]。
  void fit({
    required Rect region,
    required Rect visible,
    required Duration duration,
    required double minScale,
    required double maxScale,
    Rect? keep,
  }) {
    _stop();
    final scale = fitScale(
      region: region,
      visible: visible.size,
      minScale: minScale,
      maxScale: maxScale,
    );
    _moveTo(
      fitOffset(region: region, visible: visible, scale: scale, keep: keep),
      scale,
      duration,
    );
  }

  /// 画布停在范围外（详情面板收起，多放行的那一段没了）：平滑带回范围里；本来就在里面就不动。
  void settle(Duration duration) {
    _stop();
    final matrix = transform.value;
    _moveTo(
      Offset(matrix.storage[12], matrix.storage[13]),
      matrix.storage[0],
      duration,
    );
  }

  /// 缩放走到 [toScale]，平移走到 [target]（有 [bounds] 时先夹进范围里）。
  void _moveTo(Offset target, double toScale, Duration duration) {
    final matrix = transform.value;
    final fromScale = matrix.storage[0];
    final from = Offset(matrix.storage[12], matrix.storage[13]);
    final to = bounds?.clampOffset(target, toScale) ?? target;
    if ((to - from).distanceSquared < 0.25 &&
        (toScale - fromScale).abs() < 0.001) {
      return;
    }

    void write(double t) {
      final at = Offset.lerp(from, to, t)!;
      final scale = fromScale + (toScale - fromScale) * t;
      final moved = Matrix4.identity()
        ..translateByDouble(at.dx, at.dy, 0, 1)
        ..scaleByDouble(scale, scale, 1, 1);
      final limits = bounds;
      if (limits != null) {
        limits.setUnclamped(moved);
      } else {
        transform.value = moved;
      }
    }

    if (duration == Duration.zero) {
      write(1);
      return;
    }
    void tick() => write(AppMotion.standard.transform(_controller.value));
    _tick = tick;
    _controller
      ..duration = duration
      ..addListener(tick)
      ..forward(from: 0);
  }

  /// 手指碰到画布：停掉还没走完的平移。
  void cancel() => _stop();

  void _stop() {
    _controller.stop();
    final tick = _tick;
    if (tick != null) {
      _controller.removeListener(tick);
      _tick = null;
    }
  }

  void dispose() => _controller.dispose();
}
