import 'package:flutter/widgets.dart';

import '../motion/ambient_clock.dart';
import 'frame_budget_monitor.dart';
import 'perf_tier.dart';

class PerfScope extends InheritedNotifier<FrameBudgetMonitor> {
  const PerfScope({
    super.key,
    required FrameBudgetMonitor monitor,
    required this.clock,
    required super.child,
  }) : super(notifier: monitor);

  final AmbientClock clock;

  static PerfTier tierOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PerfScope>()?.notifier?.tier ??
      PerfTier.full;

  static AmbientClock? clockOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PerfScope>()?.clock;

  @override
  bool updateShouldNotify(PerfScope oldWidget) =>
      clock != oldWidget.clock || super.updateShouldNotify(oldWidget);
}

extension PerfContext on BuildContext {
  PerfTier get perfTier => PerfScope.tierOf(this);
}
