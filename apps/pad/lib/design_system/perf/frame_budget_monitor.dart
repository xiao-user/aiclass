import 'dart:ui' show FrameTiming;

import 'package:flutter/foundation.dart';

import '../tokens/perf.dart';
import 'perf_tier.dart';

class PerfTierChange {
  const PerfTierChange({
    required this.from,
    required this.to,
    required this.jankyFrames,
    required this.frames,
  });

  final PerfTier from;
  final PerfTier to;

  final int jankyFrames;
  final int frames;

  @override
  String toString() =>
      'perf tier ${from.name} -> ${to.name} '
      '(janky $jankyFrames/$frames)';
}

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

  PerfTier get tier => _tier;

  bool get locked => _locked;

  PerfTierChange? get lastChange => _lastChange;
  PerfTierChange? _lastChange;

  final _window = List<bool>.filled(AppPerf.windowFrames, false);
  var _head = 0;
  var _filled = 0;
  var _windowJank = 0;

  var _seen = 0;
  var _sinceChange = 0;
  var _jankSinceChange = 0;
  var _upgradesAllowed = true;
  Duration? _lastUpgradeAt;

  void onTimings(List<FrameTiming> timings) {
    for (final timing in timings) {
      record(timing.buildDuration, timing.rasterDuration);
    }
  }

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
