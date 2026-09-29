import '../../../shared/domain/enums.dart';
import 'tutor_protocol.dart';

/// 提示阶梯的解锁规则（docs/product/features/tutor.md「提示阶梯」）。
///
/// 正式环境由网关执行，这里的实现供模拟服务使用，也是网关实现的参照；
/// 两边规则必须一致，修改时同步更新文档和单元测试。
class HintPolicy {
  const HintPolicy(
    this.strictness, {
    this.idleUnlock = const Duration(seconds: 60),
  });

  final HintStrictness strictness;

  /// 看完上一级提示后停留这么久，下一级（L2/L3）自动解锁。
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
