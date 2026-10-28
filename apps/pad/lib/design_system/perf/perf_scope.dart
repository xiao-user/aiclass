import 'package:flutter/widgets.dart';

import '../motion/ambient_clock.dart';
import 'frame_budget_monitor.dart';
import 'perf_tier.dart';

/// 把性能档位和环境时钟交给整棵树（`app/perf_host.dart` 在应用根放一个）。
///
/// 没有这一层的地方（测试、预览）读到的是 [PerfTier.full]，装饰动画自己带一个本地的时钟，行为照常。
class PerfScope extends InheritedNotifier<FrameBudgetMonitor> {
  const PerfScope({
    super.key,
    required FrameBudgetMonitor monitor,
    required this.clock,
    required super.child,
  }) : super(notifier: monitor);

  final AmbientClock clock;

  /// 当前档位；档位变了，读了它的 build 会重来。
  static PerfTier tierOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PerfScope>()?.notifier?.tier ??
      PerfTier.full;

  /// 共用的环境时钟；没有 [PerfScope] 时为空。时钟对象本身不变，所以不建立依赖。
  static AmbientClock? clockOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PerfScope>()?.clock;

  @override
  bool updateShouldNotify(PerfScope oldWidget) =>
      clock != oldWidget.clock || super.updateShouldNotify(oldWidget);
}

extension PerfContext on BuildContext {
  /// 当前性能档位（读了它，档位变化时会重建）。
  PerfTier get perfTier => PerfScope.tierOf(this);
}
