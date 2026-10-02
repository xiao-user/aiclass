import 'package:aiclass_pad/features/tutor/domain/session_encouragement.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_labels.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations_zh.dart';
import 'package:flutter_test/flutter_test.dart';

SessionOutcome outcome({
  bool solved = true,
  int hintsUsed = 0,
  int maxHintLevel = 0,
  int wrongAttempts = 0,
}) => SessionOutcome(
  solved: solved,
  hintsUsed: hintsUsed,
  maxHintLevel: maxHintLevel,
  wrongAttempts: wrongAttempts,
);

void main() {
  group('SessionOutcome.encouragement', () {
    test('没用任何提示就做出来了', () {
      expect(outcome().encouragement, SessionEncouragement.noHints);
      // 做错过几次但没用提示，也算"全靠自己想出来"
      expect(
        outcome(wrongAttempts: 2).encouragement,
        SessionEncouragement.noHints,
      );
    });

    test('只用了 L1 / L2 提示，独立完成', () {
      expect(
        outcome(hintsUsed: 1, maxHintLevel: 1).encouragement,
        SessionEncouragement.lightHints,
      );
      expect(
        outcome(hintsUsed: 3, maxHintLevel: 2).encouragement,
        SessionEncouragement.lightHints,
      );
    });

    test('用到 L3 / L4 才做出来', () {
      expect(
        outcome(hintsUsed: 3, maxHintLevel: 3).encouragement,
        SessionEncouragement.helped,
      );
      expect(
        outcome(hintsUsed: 4, maxHintLevel: 4).encouragement,
        SessionEncouragement.helped,
      );
    });

    test('没有解出来：不管用没用提示', () {
      expect(
        outcome(solved: false).encouragement,
        SessionEncouragement.unsolved,
      );
      expect(
        outcome(solved: false, hintsUsed: 2, maxHintLevel: 2).encouragement,
        SessionEncouragement.unsolved,
      );
    });

    test('与"独立完成"的定义一致：独立完成 ⇔ 没解出之外的 noHints / lightHints', () {
      for (final solved in [true, false]) {
        for (var level = 0; level <= 4; level++) {
          final o = outcome(
            solved: solved,
            hintsUsed: level,
            maxHintLevel: level,
          );
          final praised =
              o.encouragement == SessionEncouragement.noHints ||
              o.encouragement == SessionEncouragement.lightHints;
          expect(praised, o.independent, reason: 'solved=$solved level=$level');
        }
      }
    });
  });

  group('鼓励语文案', () {
    final l10n = AppLocalizationsZh();

    test('四种情况都有文案，且互不相同', () {
      final labels = [
        for (final e in SessionEncouragement.values) l10n.encouragementLabel(e),
      ];
      expect(labels.every((t) => t.isNotEmpty), isTrue);
      expect(labels.toSet().length, SessionEncouragement.values.length);
    });

    test('鼓励过程，不夸"聪明"，不评判（02 第 6 节）', () {
      const banned = ['聪明', '真棒', '太棒', '厉害', '天才', '笨', '错了', '失败', '！'];
      for (final e in SessionEncouragement.values) {
        final text = l10n.encouragementLabel(e);
        for (final word in banned) {
          expect(text.contains(word), isFalse, reason: '"$text" 不应该包含"$word"');
        }
      }
    });

    test('没解出来和用了大提示时，给出下一步（过几天再来试试），不贬低', () {
      expect(
        l10n.encouragementLabel(SessionEncouragement.helped),
        contains('再来试试'),
      );
      expect(
        l10n.encouragementLabel(SessionEncouragement.unsolved),
        contains('再来试试'),
      );
    });
  });
}
