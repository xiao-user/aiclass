import 'package:flutter/services.dart';

enum AppHaptic { selection, light, medium, lightTwice, heavy }

abstract interface class HapticsDriver {
  Future<void> perform(AppHaptic haptic);
}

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
