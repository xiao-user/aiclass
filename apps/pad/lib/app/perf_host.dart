import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../design_system/design_system.dart';

/// 性能档位的宿主：[FrameBudgetMonitor] 听引擎报的帧耗时，[AmbientClock] 给装饰动画取时间，
/// 二者经 [PerfScope] 交给整棵树。规则见 docs/tech/performance.md。
///
/// - 只在 profile / release 包里听帧耗时（[observe]）：debug 包本来就慢，量出来没有意义；
/// - `--dart-define=PERF_TIER=full|balanced|lite` 指定后档位固定（[tier] 只给测试用），在设备上对比三档用；
/// - 档位变化写一行日志 `perf tier full -> balanced (janky 21/90)`，真机上用 `adb logcat | grep perf` 看。
class PerfHost extends StatefulWidget {
  const PerfHost({
    super.key,
    required this.child,
    this.tier,
    this.observe = kReleaseMode || kProfileMode,
  });

  final Widget child;

  /// 固定的档位；null 时读 `PERF_TIER`，也没有就从 `full` 起自动升降。
  final PerfTier? tier;

  /// 是否听引擎的帧耗时（自动升降档）。
  final bool observe;

  @override
  State<PerfHost> createState() => _PerfHostState();
}

class _PerfHostState extends State<PerfHost> {
  static const _tierDefine = String.fromEnvironment('PERF_TIER');

  late final PerfTier? _locked =
      widget.tier ??
      PerfTier.values.where((t) => t.name == _tierDefine).firstOrNull;
  late final FrameBudgetMonitor _monitor = FrameBudgetMonitor(
    initial: _locked ?? PerfTier.full,
    locked: _locked != null,
  );
  late final AmbientClock _clock = AmbientClock(monitor: _monitor);

  var _observing = false;

  @override
  void initState() {
    super.initState();
    if (widget.observe && _locked == null) {
      _observing = true;
      SchedulerBinding.instance.addTimingsCallback(_monitor.onTimings);
      _monitor.addListener(_logChange);
    }
  }

  void _logChange() => debugPrint('${_monitor.lastChange}');

  @override
  void dispose() {
    if (_observing) {
      SchedulerBinding.instance.removeTimingsCallback(_monitor.onTimings);
      _monitor.removeListener(_logChange);
    }
    _clock.dispose();
    _monitor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PerfScope(monitor: _monitor, clock: _clock, child: widget.child);
}
