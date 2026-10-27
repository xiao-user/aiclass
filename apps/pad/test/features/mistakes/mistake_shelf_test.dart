import 'package:aiclass_pad/features/mistakes/domain/mistake_entry.dart';
import 'package:aiclass_pad/features/mistakes/domain/mistake_shelf.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

/// 错题本书列的纯逻辑：每本书上的数字，和第一次在中央的是哪一科。
void main() {
  final now = DateTime(2026, 10, 27, 9);
  const order = [
    Subject.math,
    Subject.chinese,
    Subject.english,
    Subject.physics,
    Subject.chemistry,
  ];

  MistakeEntry entry(
    String id,
    Subject subject, {
    bool due = true,
    bool answered = true,
    bool mastered = false,
  }) => MistakeEntry(
    id: id,
    problem: Problem(id: id, stem: '题目 $id', subject: subject),
    source: MistakeSource.manual,
    finalAnswer: answered ? '答案' : null,
    createdAt: DateTime(2026, 10, 2),
    masteredAt: mastered ? DateTime(2026, 10, 20) : null,
    review: ReviewState(
      dueAt: due ? DateTime(2026, 10, 27) : DateTime(2026, 11, 5),
    ),
  );

  group('summarizeSubjects', () {
    test('每个科目都有一项：题数含已掌握的，待复习只算现在该复习的', () {
      final summaries = summarizeSubjects([
        entry('a', Subject.math),
        entry('b', Subject.math, due: false),
        entry('c', Subject.math, mastered: true),
        entry('d', Subject.math, answered: false),
        entry('e', Subject.physics),
      ], now);
      expect(summaries.keys, unorderedEquals(Subject.values));
      expect(summaries[Subject.math]!.total, 4);
      expect(
        summaries[Subject.math]!.due,
        1,
        reason: '已掌握的、还没补全答案的、没到期的都不算待复习',
      );
      expect(summaries[Subject.physics]!.total, 1);
      expect(summaries[Subject.physics]!.due, 1);
      expect(summaries[Subject.english]!.total, 0);
      expect(summaries[Subject.english]!.due, 0);
    });

    test('今天晚些时候到期的也算待复习（按天算，和复习页一致）', () {
      final summaries = summarizeSubjects([
        entry(
          'late',
          Subject.chinese,
        ).copyWith(review: ReviewState(dueAt: DateTime(2026, 10, 27, 23, 59))),
        entry(
          'tomorrow',
          Subject.chinese,
        ).copyWith(review: ReviewState(dueAt: DateTime(2026, 10, 28))),
      ], now);
      expect(summaries[Subject.chinese]!.due, 1);
    });
  });

  group('initialShelfIndex', () {
    Map<Subject, SubjectShelfSummary> summaries(Map<Subject, (int, int)> raw) =>
        {
          for (final subject in Subject.values)
            subject: SubjectShelfSummary(
              total: raw[subject]?.$1 ?? 0,
              due: raw[subject]?.$2 ?? 0,
            ),
        };

    test('这次启动以来上次打开的科目优先，哪怕别的科目待复习更多', () {
      expect(
        initialShelfIndex(
          order: order,
          summaries: summaries({Subject.math: (9, 9), Subject.physics: (1, 0)}),
          lastOpened: Subject.physics,
        ),
        3,
      );
    });

    test('没有上次打开的：待复习最多的科目；一样多取靠前的', () {
      expect(
        initialShelfIndex(
          order: order,
          summaries: summaries({
            Subject.math: (3, 1),
            Subject.english: (5, 4),
            Subject.chemistry: (5, 4),
          }),
        ),
        2,
      );
    });

    test('一道都不用复习：有错题的第一科；一本都没有：第一科', () {
      expect(
        initialShelfIndex(
          order: order,
          summaries: summaries({
            Subject.english: (2, 0),
            Subject.chemistry: (7, 0),
          }),
        ),
        2,
      );
      expect(initialShelfIndex(order: order, summaries: summaries({})), 0);
    });

    test('上次打开的科目不在书列里（以后调整了科目）：当作没有', () {
      expect(
        initialShelfIndex(
          order: const [Subject.math, Subject.english],
          summaries: summaries({Subject.english: (1, 1)}),
          lastOpened: Subject.physics,
        ),
        1,
      );
    });
  });
}
