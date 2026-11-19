import '../../../shared/domain/enums.dart';
import 'tutor_protocol.dart';

class HintPolicy {
  const HintPolicy(
    this.strictness, {
    this.idleUnlock = const Duration(seconds: 60),
  });

  final HintStrictness strictness;

  final Duration idleUnlock;

  static const int maxLevel = 4;

  int get attemptsRequiredForFullSolution => switch (strictness) {
    HintStrictness.lenient => 0,
    HintStrictness.standard => 2,
    HintStrictness.strict => 3,
  };

  HintState evaluate({
    required int usedLevel,
    required int attemptsInStep,
    required int attemptsSinceLastHint,
    required Duration sinceLastHint,
  }) {
    if (usedLevel >= maxLevel) {
      return const HintState(
        usedLevel: maxLevel,
        nextLevel: maxLevel,
        available: false,
        lockedReason: HintLockReason.maxReached,
      );
    }
    final next = usedLevel + 1;
    final open = HintState(usedLevel: usedLevel, nextLevel: next);
    if (strictness == HintStrictness.lenient || next == 1) return open;

    final triedSinceHint =
        attemptsSinceLastHint > 0 || sinceLastHint >= idleUnlock;
    final tryFirst = HintState(
      usedLevel: usedLevel,
      nextLevel: next,
      available: false,
      lockedReason: HintLockReason.tryFirst,
      unlockAfterSeconds: (idleUnlock - sinceLastHint).inSeconds.clamp(
        1,
        idleUnlock.inSeconds,
      ),
    );

    if (next < maxLevel) return triedSinceHint ? open : tryFirst;

    final required = attemptsRequiredForFullSolution;
    if (attemptsInStep < required) {
      return HintState(
        usedLevel: usedLevel,
        nextLevel: next,
        available: false,
        lockedReason: HintLockReason.needAttempts,
        attemptsNeeded: required - attemptsInStep,
      );
    }
    return triedSinceHint ? open : tryFirst;
  }
}
