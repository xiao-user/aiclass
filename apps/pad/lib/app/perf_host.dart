import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../design_system/design_system.dart';

class PerfHost extends StatefulWidget {
  const PerfHost({
    super.key,
    required this.child,
    this.tier,
    this.observe = kReleaseMode || kProfileMode,
  });

  final Widget child;

  final PerfTier? tier;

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
