import 'package:flutter/widgets.dart';

/// 书列专用：保留用户给定的 CSS linear() 节点，不以近似弹簧代替。
abstract final class AppBookMotion {
  static const duration = Duration(milliseconds: 1500);
  static const velocityBlend = .080;
  static const curve = _BookCurve();
  // (归一化时间, 位移)，包含超出 1 的过冲与低于 1 的回摆。
  static const samples = <(double, double)>[
    (0, 0),
    (.004, .002),
    (.008, .01),
    (.012, .021),
    (.016, .037),
    (.025, .085),
    (.035, .157),
    (.052, .309),
    (.085, .644),
    (.099, .778),
    (.113, .899),
    (.127, 1.001),
    (.141, 1.084),
    (.148, 1.118),
    (.155, 1.146),
    (.162, 1.17),
    (.169, 1.188),
    (.176, 1.202),
    (.184, 1.213),
    (.193, 1.218),
    (.202, 1.218),
    (.211, 1.213),
    (.221, 1.202),
    (.230, 1.188),
    (.241, 1.168),
    (.293, 1.055),
    (.306, 1.029),
    (.319, 1.007),
    (.334, .986),
    (.349, .971),
    (.364, .96),
    (.379, .954),
    (.397, .952),
    (.418, .956),
    (.439, .964),
    (.489, .988),
    (.514, .998),
    (.542, 1.006),
    (.571, 1.01),
    (.614, 1.01),
    (.709, 1.001),
    (.763, .998),
    (1, 1),
  ];

  static int _segment(double t) {
    var low = 0, high = samples.length - 1;
    while (high - low > 1) {
      final middle = (low + high) ~/ 2;
      if (samples[middle].$1 <= t) {
        low = middle;
      } else {
        high = middle;
      }
    }
    return low;
  }

  static double slope(double t) {
    final i = _segment(t.clamp(0.0, 1.0));
    final a = samples[i], b = samples[i + 1];
    return (b.$2 - a.$2) / (b.$1 - a.$1);
  }
}

class _BookCurve extends Curve {
  const _BookCurve();
  @override
  double transformInternal(double t) {
    final i = AppBookMotion._segment(t);
    final a = AppBookMotion.samples[i], b = AppBookMotion.samples[i + 1];
    return a.$2 + (b.$2 - a.$2) * (t - a.$1) / (b.$1 - a.$1);
  }
}

/// 同一曲线驱动松手吸附；短速度衔接在第一波峰前归零，不改变后续回弹。
class AppBookSnapSimulation extends Simulation {
  AppBookSnapSimulation({
    required this.start,
    required this.end,
    required double velocity,
  }) : _velocityCorrection =
           velocity - (end - start) * AppBookMotion.slope(0) / _seconds;
  final double start, end;
  final double _velocityCorrection;
  static final _seconds = AppBookMotion.duration.inMicroseconds / 1e6;

  @override
  double x(double time) {
    if (isDone(time)) return end;
    final base =
        start +
        (end - start) *
            AppBookMotion.curve.transform((time / _seconds).clamp(0.0, 1.0));
    if (time >= AppBookMotion.velocityBlend) return base;
    final decay = 1 - time / AppBookMotion.velocityBlend;
    return base + _velocityCorrection * time * decay * decay;
  }

  @override
  double dx(double time) {
    if (isDone(time)) return 0;
    final base =
        (end - start) * AppBookMotion.slope(time / _seconds) / _seconds;
    if (time >= AppBookMotion.velocityBlend) return base;
    final t = time / AppBookMotion.velocityBlend;
    return base + _velocityCorrection * (1 - t) * (1 - 3 * t);
  }

  @override
  bool isDone(double time) => time >= _seconds;
}
