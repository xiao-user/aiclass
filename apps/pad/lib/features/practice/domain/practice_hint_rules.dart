import '../../../shared/domain/enums.dart';

/// 练习里「给我一个提示」的规则（docs/product/features/practice.md）。
abstract final class PracticeHintRules {
  /// 一道题上最多几级提示：L1 方向、L2 关键一步。家长把提示严格度设成"严格"时只给 L1。
  /// 要更多帮助就走「AI 带我做这题」（讲题里有完整的提示阶梯）。
  static int maxLevel(HintStrictness strictness) =>
      strictness == HintStrictness.strict ? 1 : 2;
}
