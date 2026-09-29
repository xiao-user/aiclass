import 'package:aiclass_pad/features/tutor/domain/hint_policy.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  HintState evaluate(
    HintStrictness strictness, {
    int used = 0,
    int attempts = 0,
    int sinceHintAttempts = 0,
    Duration since = Duration.zero,
  }) => HintPolicy(strictness).evaluate(
    usedLevel: used,
    attemptsInStep: attempts,
    attemptsSinceLastHint: sinceHintAttempts,
    sinceLastHint: since,
  );

  group('标准严格度', () {
    test('L1 随时可用', () {
      expect(evaluate(HintStrictness.standard).available, isTrue);
    });

    test('看完 L1 后，要先尝试一次才解锁 L2，并给出自动解锁的倒计时', () {
      final locked = evaluate(
        HintStrictness.standard,
        used: 1,
        since: const Duration(seconds: 20),
      );
      expect(locked.available, isFalse);
      expect(locked.lockedReason, HintLockReason.tryFirst);
      expect(locked.unlockAfterSeconds, 40);

      expect(
        evaluate(
          HintStrictness.standard,
          used: 1,
          sinceHintAttempts: 1,
        ).available,
        isTrue,
      );
    });

    test('停留超过 60 秒，L2 自动解锁', () {
      final state = evaluate(
        HintStrictness.standard,
        used: 1,
        since: const Duration(seconds: 61),
      );
      expect(state.available, isTrue);
    });

    test('L4 完整讲解需要这一步尝试过 2 次', () {
      final locked = evaluate(
        HintStrictness.standard,
        used: 3,
        attempts: 1,
        sinceHintAttempts: 1,
      );
      expect(locked.lockedReason, HintLockReason.needAttempts);
      expect(locked.attemptsNeeded, 1);
      expect(
        evaluate(
          HintStrictness.standard,
          used: 3,
          attempts: 2,
          sinceHintAttempts: 1,
        ).available,
        isTrue,
      );
    });

    test('四级都用完后不再提供', () {
      final state = evaluate(HintStrictness.standard, used: 4, attempts: 5);
      expect(state.available, isFalse);
      expect(state.exhausted, isTrue);
    });
  });

  test('宽松：任何级别随时可看', () {
    expect(evaluate(HintStrictness.lenient, used: 3).available, isTrue);
  });

  test('严格：L4 需要尝试 3 次', () {
    final locked = evaluate(
      HintStrictness.strict,
      used: 3,
      attempts: 2,
      sinceHintAttempts: 1,
    );
    expect(locked.attemptsNeeded, 1);
    expect(
      evaluate(
        HintStrictness.strict,
        used: 3,
        attempts: 3,
        sinceHintAttempts: 1,
      ).available,
      isTrue,
    );
  });
}
