import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';

import '../tokens/perf.dart';
import 'perf_tier.dart';

/// 一次档位变化（给日志用）。
class PerfTierChange {
  const PerfTierChange({
    required this.from,
    required this.to,
    required this.jankyFrames,
    required this.frames,
  });

  final PerfTier from;
  final PerfTier to;

  /// 做出决定时统计的卡顿帧数 / 总帧数。
  final int jankyFrames;
  final int frames;

  @override
  String toString() =>
      'perf tier ${from.name} -> ${to.name} '
      '(janky $jankyFrames/$frames)';
}

/// 帧耗时监视：按最近的卡顿比例给整个 App 定一个性能档位（[PerfTier]）。
///
/// - 最近 [AppPerf.windowFrames] 帧里卡顿帧（build 或 raster 超过 [AppPerf.jankFrame]）占
///   [AppPerf.downgradeShare] 以上，降一档；
/// - 在当前档位上攒够 [AppPerf.upgradeFrames] 帧、卡顿帧不到 [AppPerf.upgradeShare]，升一档；
/// - 升上去之后 [AppPerf.flapWindow] 内又降下来，本次运行不再升；
/// - 启动后前 [AppPerf.warmupFrames] 帧不计；
/// - [locked]（`--dart-define=PERF_TIER` 指定）时档位固定不变。
///
/// 只在 profile / release 包里接线（`app/perf_host.dart`）；测试直接调 [record]。
class FrameBudgetMonitor extends ChangeNotifier {
  FrameBudgetMonitor({
    PerfTier initial = PerfTier.full,
    this._locked = false,
    Duration Function()? now,
  }) : _tier = initial,
       _now = now ?? _monotonic();

  static Duration Function() _monotonic() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  final bool _locked;
  final Duration Function() _now;
  PerfTier _tier;

  /// 当前档位。
  PerfTier get tier => _tier;

  /// 档位是否被指定死了。
  bool get locked => _locked;

  /// 最近一次档位变化。
  PerfTierChange? get lastChange => _lastChange;
  PerfTierChange? _lastChange;

  // 滑动窗口：环形缓冲，true = 卡顿帧。
  final _window = List<bool>.filled(AppPerf.windowFrames, false);
  var _head = 0;
  var _filled = 0;
  var _windowJank = 0;

  var _seen = 0;
  var _sinceChange = 0;
  var _jankSinceChange = 0;
  var _upgradesAllowed = true;
  Duration? _lastUpgradeAt;

  /// 引擎报告的一批帧耗时（`SchedulerBinding.addTimingsCallback` 的回调）。
  void onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      record(timing.buildDuration, timing.rasterDuration);
    }
  }

  /// 记一帧。
  void record(Duration build, Duration raster) {
    if (_locked) return;
    _seen++;
    if (_seen <= AppPerf.warmupFrames) return;
    final janky = build > AppPerf.jankFrame || raster > AppPerf.jankFrame;
    _push(janky);
    _sinceChange++;
    if (janky) _jankSinceChange++;
    if (_filled < AppPerf.windowFrames) return;

    final windowShare = _windowJank / AppPerf.windowFrames;
    if (windowShare >= AppPerf.downgradeShare && _tier != PerfTier.lite) {
      _move(_tier.lower);
      return;
    }
    if (_tier != PerfTier.full &&
        _upgradesAllowed &&
        _sinceChange >= AppPerf.upgradeFrames &&
        _jankSinceChange / _sinceChange <= AppPerf.upgradeShare) {
      _move(_tier.higher);
    }
  }

  void _push(bool janky) {
    if (_filled == AppPerf.windowFrames) {
      if (_window[_head]) _windowJank--;
    } else {
      _filled++;
    }
    _window[_head] = janky;
    if (janky) _windowJank++;
    _head = (_head + 1) % AppPerf.windowFrames;
  }

  void _move(PerfTier to) {
    final from = _tier;
    final now = _now();
    if (to.index > from.index) {
      // 降档：刚升上去不久就又撑不住，之后不再升
      final upgradedAt = _lastUpgradeAt;
      if (upgradedAt != null && now - upgradedAt < AppPerf.flapWindow) {
        _upgradesAllowed = false;
      }
    } else {
      _lastUpgradeAt = now;
    }
    _lastChange = PerfTierChange(
      from: from,
      to: to,
      jankyFrames: _windowJank,
      frames: _filled,
    );
    _tier = to;
    _head = 0;
    _filled = 0;
    _windowJank = 0;
    _sinceChange = 0;
    _jankSinceChange = 0;
    _window.fillRange(0, _window.length, false);
    notifyListeners();
  }
}
