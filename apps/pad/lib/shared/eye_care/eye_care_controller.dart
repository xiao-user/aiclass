import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics.dart';
import '../../core/utils/clock.dart';
import '../data/settings_providers.dart';
import 'usage_repository.dart';

class EyeCareState {
  const EyeCareState({
    this.continuousSeconds = 0,
    this.todaySeconds = 0,
    this.resting = false,
    this.restRemaining = 0,
    this.snoozeUsed = false,
    this.limitReached = false,
  });

  final int continuousSeconds;
  final int todaySeconds;

  /// 正在显示休息提醒。
  final bool resting;

  /// 远眺倒计时剩余秒数，0 表示可以继续学习。
  final int restRemaining;

  /// 这一次提醒是否已经用过"再学 5 分钟"。
  final bool snoozeUsed;
  final bool limitReached;

  int get todayMinutes => todaySeconds ~/ 60;

  EyeCareState copyWith({
    int? continuousSeconds,
    int? todaySeconds,
    bool? resting,
    int? restRemaining,
    bool? snoozeUsed,
    bool? limitReached,
  }) => EyeCareState(
    continuousSeconds: continuousSeconds ?? this.continuousSeconds,
    todaySeconds: todaySeconds ?? this.todaySeconds,
    resting: resting ?? this.resting,
    restRemaining: restRemaining ?? this.restRemaining,
    snoozeUsed: snoozeUsed ?? this.snoozeUsed,
    limitReached: limitReached ?? this.limitReached,
  );
}

final eyeCareProvider = NotifierProvider<EyeCareController, EyeCareState>(
  EyeCareController.new,
);

/// 护眼计时（docs/product/02-pad-experience.md 第 8 节）：
/// 连续使用到家长设定的间隔就提醒休息 20 秒；每日用时到上限时提醒，之后每 5 分钟再提醒。
class EyeCareController extends Notifier<EyeCareState> {
  static const restSeconds = 20;
  static const snoozeSeconds = 5 * 60;
  static const _flushEverySeconds = 30;

  Timer? _ticker;
  bool _foreground = true;
  int _unsaved = 0;
  DateTime? _pausedAt;
  DateTime? _limitQuietUntil;
  DateTime _day = DateTime.now();

  /// 在 build 中取好，onDispose 里不能再使用 ref。
  late UsageRepository _usage;
  late Clock _clock;

  DateTime get _now => _clock.now();

  @override
  EyeCareState build() {
    _usage = ref.read(usageRepositoryProvider);
    _clock = ref.read(clockProvider);
    _day = _now;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    ref.onDispose(() {
      _ticker?.cancel();
      unawaited(_flush());
    });
    unawaited(_loadToday());
    return const EyeCareState();
  }

  Future<void> _loadToday() async {
    final seconds = await _usage.secondsOn(_day);
    if (ref.mounted) {
      state = state.copyWith(todaySeconds: state.todaySeconds + seconds);
    }
  }

  void _tick() {
    if (!_foreground) return;
    if (state.resting) {
      if (state.restRemaining > 0) {
        state = state.copyWith(restRemaining: state.restRemaining - 1);
      }
      return;
    }

    final now = _now;
    if (!now.isSameDay(_day)) {
      unawaited(_flush());
      _day = now;
      state = state.copyWith(todaySeconds: 0, limitReached: false);
    }

    _unsaved++;
    if (_unsaved >= _flushEverySeconds) unawaited(_flush());

    final settings = ref.read(parentSettingsProvider);
    final continuous = state.continuousSeconds + 1;
    final today = state.todaySeconds + 1;
    final restDue = continuous >= settings.breakIntervalMinutes * 60;
    final limit = settings.dailyLimitMinutes * 60;
    final quiet = _limitQuietUntil != null && now.isBefore(_limitQuietUntil!);
    final limitDue =
        limit > 0 && today >= limit && !quiet && !state.limitReached;

    state = state.copyWith(
      continuousSeconds: continuous,
      todaySeconds: today,
      resting: restDue,
      restRemaining: restDue ? restSeconds : 0,
      limitReached: state.limitReached || limitDue,
    );
    if (restDue) ref.read(analyticsProvider).track('eye_rest_reminder');
  }

  /// App 切到后台：暂停计时。离开超过 5 分钟视为已经休息过。
  void pause() {
    _foreground = false;
    _pausedAt = _now;
    unawaited(_flush());
  }

  void resume() {
    _foreground = true;
    final pausedAt = _pausedAt;
    if (pausedAt != null &&
        _now.difference(pausedAt) >= const Duration(minutes: 5)) {
      state = state.copyWith(
        continuousSeconds: 0,
        resting: false,
        snoozeUsed: false,
      );
    }
    _pausedAt = null;
  }

  /// "再学 5 分钟"：每次提醒只能用一次。
  void snooze() {
    if (state.snoozeUsed) return;
    final interval = ref.read(parentSettingsProvider).breakIntervalMinutes * 60;
    state = state.copyWith(
      resting: false,
      snoozeUsed: true,
      continuousSeconds: (interval - snoozeSeconds).clamp(0, interval),
    );
  }

  void finishRest() {
    if (state.restRemaining > 0) return;
    state = state.copyWith(
      resting: false,
      continuousSeconds: 0,
      snoozeUsed: false,
    );
  }

  void dismissLimit() {
    _limitQuietUntil = _now.add(const Duration(seconds: snoozeSeconds));
    state = state.copyWith(limitReached: false);
  }

  Future<void> _flush() async {
    final seconds = _unsaved;
    _unsaved = 0;
    await _usage.addSeconds(_day, seconds);
  }
}
