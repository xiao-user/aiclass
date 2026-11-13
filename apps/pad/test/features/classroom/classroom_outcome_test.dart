// 揭晓后学生端留下什么：学情记录（客观 / 只记活动 / 不记）和错题本（docs/product/features/classroom.md「规则」）。
import 'package:aiclass_pad/features/classroom/domain/classroom_outcome.dart';
import 'package:aiclass_pad/features/classroom/presentation/classroom_controller.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter_test/flutter_test.dart';

const lessonId = 'les_7Kq2Lm9Pz4Xw';

cp.ItemPublic item({cp.ItemKind kind = cp.ItemKind.choice}) => cp.ItemPublic(
  itemId: 'itm_q001',
  kind: kind,
  source: cp.ItemSource.bank,
  problem: const cp.ProblemPublic(
    id: 'cmm-718',
    type: cp.ProblemType.choice,
    stem: 'CE 的长是',
    options: [
      cp.ProblemOption(key: 'a', text: r'$2$'),
      cp.ProblemOption(key: 'b', text: r'$4$'),
    ],
    figures: [],
  ),
  kp: const ['m9a-circle'],
  difficulty: 2,
  aiGenerated: false,
);

cp.ItemRevealedBody revealed({
  cp.Answer? answer = const cp.AnswerChoice(option: 'a'),
  bool? correct = false,
  cp.EvidenceKind evidence = cp.EvidenceKind.objective,
  cp.AnswerKey key = const cp.AnswerKeyChoice(
    option: 'b',
    answerLabel: r'B. $4$',
    keyStatus: cp.KeyStatus.corroborated,
  ),
}) => cp.ItemRevealedBody(
  itemId: 'itm_q001',
  key: key,
  yours: cp.StudentResult(
    submissionId: answer == null
        ? null
        : '3f2b6c1e-8d4a-4e2b-9c1d-5a6b7c8d9e0f',
    answer: answer,
    correct: correct,
  ),
  evidence: evidence,
);

ClassroomOutcome outcomeOf(cp.ItemRevealedBody body, {cp.ItemPublic? of}) =>
    classroomOutcome(
      lessonId: lessonId,
      revealed: body,
      item: of,
      elapsedMs: 21500,
      at: DateTime.utc(2026, 11, 12, 9),
    );

void main() {
  test('答错、答案键可信：记一条客观的错题证据，进错题本；记录 ID 固定', () {
    final outcome = outcomeOf(revealed(), of: item());
    final record = outcome.record!;
    expect(record.id, 'classroom:$lessonId:itm_q001');
    expect(record.outcome, PracticeOutcome.wrong);
    expect(record.evidenceKind, EvidenceKind.objective);
    expect(record.source, PracticeSource.classroom);
    expect(record.setId, lessonId);
    expect(record.durationMs, 21500);
    expect(outcome.addMistake, isTrue);
  });

  test('答对：独立做对，不进错题本', () {
    final outcome = outcomeOf(
      revealed(answer: const cp.AnswerChoice(option: 'b'), correct: true),
      of: item(),
    );
    expect(outcome.record!.outcome, PracticeOutcome.independent);
    expect(outcome.addMistake, isFalse);
  });

  test('答案键没核验：只记活动，不进错题本', () {
    final outcome = outcomeOf(
      revealed(evidence: cp.EvidenceKind.activityOnly),
      of: item(),
    );
    expect(outcome.record!.evidenceKind, EvidenceKind.activityOnly);
    expect(outcome.addMistake, isFalse);
  });

  test('主观题和"只看分布"的题：只记活动', () {
    final subjective = outcomeOf(
      revealed(
        answer: cp.AnswerPhoto(url: '/files/${'a' * 64}.jpg'),
        correct: null,
        evidence: cp.EvidenceKind.activityOnly,
        key: const cp.AnswerKeyNone(
          answerLabel: '',
          keyStatus: cp.KeyStatus.unconfirmed,
        ),
      ),
      of: item(kind: cp.ItemKind.subjective),
    );
    expect(subjective.record!.evidenceKind, EvidenceKind.activityOnly);
    expect(subjective.addMistake, isFalse);
  });

  test('没交、迟到没见过题、判了分却没有对错：都不记', () {
    expect(outcomeOf(revealed(answer: null), of: item()).record, isNull);
    expect(outcomeOf(revealed()).record, isNull);
    expect(outcomeOf(revealed(correct: null), of: item()).record, isNull);
  });

  test('「AI 带我订正」只带协议认的三种作答', () {
    expect(correctionAttemptOf(const cp.AnswerChoice(option: 'a'))?.value, 'a');
    expect(
      correctionAttemptOf(const cp.AnswerNumber(text: '1/2'))?.kind,
      'number',
    );
    expect(
      correctionAttemptOf(const cp.AnswerMultiChoice(options: ['a', 'b'])),
      isNull,
    );
    expect(correctionAttemptOf(null), isNull);
  });

  test('课上的题转成平板的题目：选项、知识点都带上', () {
    final problem = problemFromItem(item());
    expect(problem.type, ProblemType.choice);
    expect(problem.options.map((o) => o.key), ['a', 'b']);
    expect(problem.knowledgePointIds, ['m9a-circle']);
  });
}
