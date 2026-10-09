import 'package:flutter/services.dart';

/// 触感的几种力度。
enum AppHaptic {
  /// 选中、切页签：最轻的"嗒"。
  selection,

  /// 实心主按钮按下。
  light,

  /// 答对、一组做完。
  medium,

  /// 答错：轻两下（间隔 70 ms），不重。
  lightTwice,

  /// 知识点真正掌握。
  heavy,
}

/// 触感的执行者。测试里换成记录用的假实现。
abstract interface class HapticsDriver {
  Future<void> perform(AppHaptic haptic);
}

/// 系统的触感反馈（iOS 的 Taptic Engine、安卓的振动）。
class SystemHaptics implements HapticsDriver {
  const SystemHaptics();

  static const _twiceGap = Duration(milliseconds: 70);

  @override
  Future<void> perform(AppHaptic haptic) async {
    switch (haptic) {
      case AppHaptic.selection:
        await HapticFeedback.selectionClick();
      case AppHaptic.light:
        await HapticFeedback.lightImpact();
      case AppHaptic.medium:
        await HapticFeedback.mediumImpact();
      case AppHaptic.lightTwice:
        await HapticFeedback.lightImpact();
        await Future<void>.delayed(_twiceGap);
        await HapticFeedback.lightImpact();
      case AppHaptic.heavy:
        await HapticFeedback.heavyImpact();
    }
  }
}
