import 'package:classroom_protocol/classroom_protocol.dart' as cp;

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';

final class ClassroomOutcome {
  const ClassroomOutcome({required this.record, required this.addMistake});

  final PracticeRecord? record;

  final bool addMistake;

  static const none = ClassroomOutcome(record: null, addMistake: false);
}

String classroomRecordId(String lessonId, String itemId) =>
    'classroom:$lessonId:$itemId';

ProblemType problemTypeOf(cp.ProblemType type) => switch (type) {
  cp.ProblemType.choice => ProblemType.choice,
  cp.ProblemType.fill => ProblemType.fill,
  cp.ProblemType.solve => ProblemType.solve,
};

Problem problemFromItem(
  cp.ItemPublic item, {
  List<ProblemFigure> figures = const [],
}) => Problem(
  id: item.problem.id,
  type: problemTypeOf(item.problem.type),
  stem: item.problem.stem,
  options: [
    for (final option in item.problem.options)
      ProblemOption(key: option.key, text: option.text),
  ],
  figures: figures,
  knowledgePointIds: List.of(item.kp),
);

ClassroomOutcome classroomOutcome({
  required String lessonId,
  required cp.ItemRevealedBody revealed,
  required cp.ItemPublic? item,
  required int elapsedMs,
  required DateTime at,
}) {
  final yours = revealed.yours;
  if (item == null || yours.answer == null) return ClassroomOutcome.none;
  final subjective =
      item.kind == cp.ItemKind.subjective || revealed.key is cp.AnswerKeyNone;
  final correct = yours.correct;
  if (correct == null && !subjective) return ClassroomOutcome.none;
  final objective =
      revealed.evidence == cp.EvidenceKind.objective && !subjective;
  return ClassroomOutcome(
    record: PracticeRecord(
      id: classroomRecordId(lessonId, item.itemId),
      problemId: item.problem.id,
      kpIds: List.of(item.kp),
      outcome: correct == true
          ? PracticeOutcome.independent
          : PracticeOutcome.wrong,
      difficulty: item.difficulty,
      type: problemTypeOf(item.problem.type),
      source: PracticeSource.classroom,
      at: at,
      setId: lessonId,
      evidenceKind: objective
          ? EvidenceKind.objective
          : EvidenceKind.activityOnly,
      durationMs: elapsedMs,
    ),
    addMistake: objective && correct == false,
  );
}
