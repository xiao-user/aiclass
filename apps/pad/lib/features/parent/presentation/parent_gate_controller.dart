import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/parent_pin_service.dart';

class ParentGateState {
  const ParentGateState({
    this.unlockedUntil,
    this.failures = 0,
    this.lockedUntil,
  });

  final DateTime? unlockedUntil;
  final int failures;
  final DateTime? lockedUntil;
}

final parentGateProvider =
    NotifierProvider<ParentGateController, ParentGateState>(
      ParentGateController.new,
    );

class ParentGateController extends Notifier<ParentGateState> {
  static const validFor = Duration(minutes: 5);
  static const maxFailures = 5;
  static const lockout = Duration(minutes: 1);

  @override
  ParentGateState build() => const ParentGateState();

  DateTime get _now => ref.read(clockProvider).now();

  bool get isUnlocked {
    final until = state.unlockedUntil;
    return until != null && _now.isBefore(until);
  }

  bool get isLockedOut {
    final until = state.lockedUntil;
    return until != null && _now.isBefore(until);
  }

  int get remainingAttempts => maxFailures - state.failures;

  Future<bool> verify(String pin) async {
    if (isLockedOut) return false;
    final ok = await ref.read(parentPinServiceProvider).verify(pin);
    ref.read(analyticsProvider).track('parent_gate', {'success': ok});
    if (ok) {
      state = ParentGateState(unlockedUntil: _now.add(validFor));
      return true;
    }
    final failures = state.failures + 1;
    state = failures >= maxFailures
        ? ParentGateState(lockedUntil: _now.add(lockout))
        : ParentGateState(failures: failures);
    return false;
  }

  Future<void> setPinAndUnlock(String pin) async {
    await ref.read(parentPinServiceProvider).setPin(pin);
    state = ParentGateState(unlockedUntil: _now.add(validFor));
  }

  void lock() {
    if (state.unlockedUntil != null) state = const ParentGateState();
  }
}
