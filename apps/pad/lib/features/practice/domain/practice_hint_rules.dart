import '../../../shared/domain/enums.dart';

abstract final class PracticeHintRules {
  static int maxLevel(HintStrictness strictness) =>
      strictness == HintStrictness.strict ? 1 : 2;
}
