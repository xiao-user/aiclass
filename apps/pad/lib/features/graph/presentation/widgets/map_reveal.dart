import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import 'map_bounds.dart';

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

  void reveal({
    required Rect node,
    required Rect visible,
    required Duration duration,
  }) {
    _stop();
    final matrix = transform.value;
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

  void settle(Duration duration) {
    _stop();
    final matrix = transform.value;
    _moveTo(
      Offset(matrix.storage[12], matrix.storage[13]),
      matrix.storage[0],
      duration,
    );
  }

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
