import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';

class MapBounds {
  MapBounds({required this.transform}) {
    transform.addListener(_apply);
  }

  final TransformationController transform;

  Size content = Size.zero;

  Size viewport = Size.zero;

  double obscuredRight = 0;

  static const margin = AppSizes.graphPanMargin;

  bool _applying = false;
  bool _bypass = false;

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
    final atStart = edge;
    final atEnd = view - size - edge;
    final low = math.min(atStart, atEnd) - slack;
    final high = math.max(atStart, atEnd);
    return value.clamp(low, high).toDouble();
  }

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
