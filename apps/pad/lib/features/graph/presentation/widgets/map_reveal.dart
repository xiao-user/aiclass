import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import 'map_bounds.dart';

/// 把视口里的 [node]（视口坐标）带进 [visible] 需要平移多少；已经完全在里面就是 [Offset.zero]。
///
/// 节点比可见区域还大（画布放大了很多）时放不下整个，改成让它的中心对准可见区域的中心。
Offset revealShift(Rect node, Rect visible) {
  double axis(double nodeStart, double nodeEnd, double from, double to) {
    if (nodeEnd - nodeStart > to - from) {
      return (from + to) / 2 - (nodeStart + nodeEnd) / 2;
    }
    if (nodeStart < from) return from - nodeStart;
    if (nodeEnd > to) return to - nodeEnd;
    return 0;
  }

  return Offset(
    axis(node.left, node.right, visible.left, visible.right),
    axis(node.top, node.bottom, visible.top, visible.bottom),
  );
}

/// 选中的节点被前层的详情面板盖住（或本来就在视口外）时，把画布平移到它露出来。
///
/// 画布是 `InteractiveViewer`，位置由 [TransformationController] 的矩阵决定；这里只改平移，不动缩放。
/// 平移的动画用 [AppMotion.normal]（尊重"减少动态效果"）；手指一碰画布就该 [cancel]，不和手势抢。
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
    _moveTo(Offset(dx + shift.dx, dy + shift.dy), duration);
  }

  /// 画布停在范围外（详情面板收起，多放行的那一段没了）：平滑带回范围里；本来就在里面就不动。
  void settle(Duration duration) {
    _stop();
    final matrix = transform.value;
    _moveTo(Offset(matrix.storage[12], matrix.storage[13]), duration);
  }

  /// 缩放不变，平移到 [target]（有 [bounds] 时先夹进范围里）。
  void _moveTo(Offset target, Duration duration) {
    final matrix = transform.value;
    final scale = matrix.storage[0];
    final from = Offset(matrix.storage[12], matrix.storage[13]);
    final to = bounds?.clampOffset(target, scale) ?? target;
    if ((to - from).distanceSquared < 0.25) return;

    void write(double t) {
      final at = Offset.lerp(from, to, t)!;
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
