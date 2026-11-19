import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

class AppSpring {
  AppSpring(this.description)
    : _simulation = SpringSimulation(description, 0, 1, 0),
      duration = _settle(description);

  final SpringDescription description;
  final SpringSimulation _simulation;

  final Duration duration;

  late final Curve curve = _SpringCurve(this);

  double transform(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    return _simulation.x(t * duration.inMicroseconds / 1e6);
  }

  double get overshoot {
    var peak = 0.0;
    for (var i = 1; i <= 200; i++) {
      peak = peak < transform(i / 200) ? transform(i / 200) : peak;
    }
    return peak > 1 ? peak - 1 : 0;
  }

  static Duration _settle(SpringDescription description) {
    final simulation = SpringSimulation(
      description,
      0,
      1,
      0,
      tolerance: const Tolerance(distance: 0.002, velocity: 0.02),
    );
    for (var ms = 1; ms < 3000; ms++) {
      if (simulation.isDone(ms / 1000)) return Duration(milliseconds: ms);
    }
    return const Duration(seconds: 3);
  }
}

class _SpringCurve extends Curve {
  const _SpringCurve(this.spring);

  final AppSpring spring;

  @override
  double transformInternal(double t) => spring.transform(t);
}

abstract final class AppSprings {
  static final snappy = AppSpring(
    const SpringDescription(mass: 1, stiffness: 520, damping: 30),
  );

  static final bouncy = AppSpring(
    const SpringDescription(mass: 1, stiffness: 380, damping: 20),
  );

  static final gentle = AppSpring(
    const SpringDescription(mass: 1, stiffness: 200, damping: 24),
  );
}

extension AppSpringContext on BuildContext {
  Duration springDuration(AppSpring spring) =>
      MediaQuery.disableAnimationsOf(this) ? Duration.zero : spring.duration;

  bool get reduceMotion => MediaQuery.disableAnimationsOf(this);
}
