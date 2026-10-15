import 'tutor_protocol.dart';

/// 讲题结束时给学生的鼓励语属于哪一种。原则：具体、鼓励过程、不评判、给出下一步；
/// 不夸"聪明"，也不因为用了提示或没解出来就贬低（见 docs/product/03-design-system.md 第 5.2 节）。
/// 具体文案在 ARB 里，映射见 `tutor_labels.dart`。
enum SessionEncouragement {
  /// 一个提示都没用就做出来了。
  noHints,

  /// 只用了 L1 / L2 提示后完成。
  lightHints,

  /// 用到了 L3 / L4 提示才做出来。
  helped,

  /// 没有解出来。
  unsolved,
}

extension SessionOutcomeEncouragement on SessionOutcome {
  SessionEncouragement get encouragement {
    if (!solved || !evidenceEligible) return SessionEncouragement.unsolved;
    if (hintsUsed == 0) return SessionEncouragement.noHints;
    return maxHintLevel < 3
        ? SessionEncouragement.lightHints
        : SessionEncouragement.helped;
  }
}
