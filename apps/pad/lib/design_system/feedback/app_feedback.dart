import 'package:flutter/widgets.dart';

import 'app_haptics.dart';
import 'app_sound.dart';
import 'quiet_hours.dart';
import 'sound_player.dart';

/// 页面里发生的、值得有回应的事。每一种对应一个音效和一种触感
/// （不是每种都有：提示只有声音，没有触感）。
enum FeedbackEvent {
  /// 实心主按钮、页签。
  press(sound: AppSound.tap, haptic: AppHaptic.light),

  /// 切页签：和主按钮一样的"嗒"，触感是轻轻的选择。
  tab(sound: AppSound.tap, haptic: AppHaptic.selection),

  /// 选中一个选项、点图谱节点。
  select(sound: AppSound.select, haptic: AppHaptic.selection),

  /// 答对。
  correct(sound: AppSound.correct, haptic: AppHaptic.medium),

  /// 答错：轻、低、短，不责备。
  wrong(sound: AppSound.wrong, haptic: AppHaptic.lightTwice),

  /// 提示出现。
  hint(sound: AppSound.hint),

  /// 进入一组练习。
  start(sound: AppSound.whoosh),

  /// 一组做完。
  complete(sound: AppSound.complete, haptic: AppHaptic.medium),

  /// 知识点真正掌握（里程碑）。
  mastery(sound: AppSound.mastery, haptic: AppHaptic.heavy);

  const FeedbackEvent({this.sound, this.haptic});

  final AppSound? sound;
  final AppHaptic? haptic;
}

/// 音量档。
enum SoundVolume {
  standard(0.8),
  light(0.45);

  const SoundVolume(this.level);

  /// 0～1，播放时交给播放器。
  final double level;
}

/// 声音与触感的设置（学生在"我的 → 声音与触感"里改）。
@immutable
class FeedbackSettings {
  const FeedbackSettings({
    this.soundEnabled = true,
    this.volume = SoundVolume.standard,
    this.hapticsEnabled = true,
  });

  final bool soundEnabled;
  final SoundVolume volume;
  final bool hapticsEnabled;
}

/// 页面触发声音和触感的**唯一**入口（页面里不直接用播放器和 `HapticFeedback`，
/// `test/design_system/design_rules_test.dart` 检查）。
///
/// 规则：声音默认开、偏轻；安静时段只保留触感；同一时刻只播一个，优先级高的盖过低的；
/// 同一个声音 80 ms 内不重复；播放失败不影响界面。
abstract interface class FeedbackSink {
  void fire(FeedbackEvent event);
}

/// 什么都不做（没有放 [AppFeedbackScope] 的地方、测试里）。
class NoFeedback implements FeedbackSink {
  const NoFeedback();

  @override
  void fire(FeedbackEvent event) {}
}

class AppFeedback implements FeedbackSink {
  AppFeedback({
    required this.player,
    required this.haptics,
    required this.settings,
    required this.now,
    this.quietHours = const QuietHours(),
  });

  final SoundPlayer player;
  final HapticsDriver haptics;

  /// 每次触发时现取，设置改了马上生效。
  final FeedbackSettings Function() settings;
  final DateTime Function() now;
  final QuietHours quietHours;

  /// 同一个声音多久内不重复；比它优先级低的声音，在更高优先级的声音之后多久内被盖过。
  static const repeatGap = Duration(milliseconds: 80);
  static const overrideWindow = Duration(milliseconds: 400);

  final _lastPlayed = <AppSound, DateTime>{};
  AppSound? _latest;
  DateTime? _latestAt;

  @override
  void fire(FeedbackEvent event) {
    final config = settings();
    final time = now();
    final haptic = event.haptic;
    if (config.hapticsEnabled && haptic != null) {
      _safely(() => haptics.perform(haptic));
    }

    final sound = event.sound;
    if (sound == null || !config.soundEnabled || quietHours.contains(time)) {
      return;
    }
    final last = _lastPlayed[sound];
    if (last != null && time.difference(last) < repeatGap) return;

    // 刚响过一个更重要的声音：这个让路（答对的同时，选中的"嗒"不再响）
    final latest = _latest;
    final latestAt = _latestAt;
    if (latest != null &&
        latestAt != null &&
        latest.priority > sound.priority &&
        time.difference(latestAt) < overrideWindow) {
      return;
    }

    _lastPlayed[sound] = time;
    _latest = sound;
    _latestAt = time;
    _safely(() => player.play(sound, volume: config.volume.level));
  }

  void _safely(Future<void> Function() action) {
    // 声音和触感是锦上添花：任何失败都不能影响学习
    action().catchError((Object _) {});
  }

  /// 只留触感、不出声（课堂模式：docs/product/features/classroom.md「声音」）。
  FeedbackSink get hapticsOnly => _HapticsOnlyFeedback(this);
}

class _HapticsOnlyFeedback implements FeedbackSink {
  const _HapticsOnlyFeedback(this._inner);

  final AppFeedback _inner;

  @override
  void fire(FeedbackEvent event) {
    final haptic = event.haptic;
    if (_inner.settings().hapticsEnabled && haptic != null) {
      _inner._safely(() => _inner.haptics.perform(haptic));
    }
  }
}

/// 把一个反馈出口换成只留触感的（不是 [AppFeedback] 的原样返回，比如测试里的 [NoFeedback]）。
FeedbackSink hapticsOnlyFeedback(FeedbackSink sink) => sink is AppFeedback ? sink.hapticsOnly : sink;

/// 把 [FeedbackSink] 放进组件树，设计系统里的组件（选项块、按钮）和页面从这里取。
class AppFeedbackScope extends InheritedWidget {
  const AppFeedbackScope({super.key, required this.sink, required super.child});

  final FeedbackSink sink;

  static FeedbackSink of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppFeedbackScope>()?.sink ??
      const NoFeedback();

  @override
  bool updateShouldNotify(AppFeedbackScope old) => sink != old.sink;
}

extension AppFeedbackContext on BuildContext {
  /// 触发声音和触感：`context.feedback.fire(FeedbackEvent.correct)`。
  FeedbackSink get feedback => AppFeedbackScope.of(this);
}
