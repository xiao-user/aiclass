import 'package:classroom_protocol/classroom_protocol.dart' as cp;

import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';

/// 揭晓时这道题在学生端留下什么（docs/product/features/classroom.md「规则」、F 第 7.4 节）：
/// 一条学情记录（或者不记）、要不要进错题本。纯函数，契约样例约束。
final class ClassroomOutcome {
  const ClassroomOutcome({required this.record, required this.addMistake});

  /// null = 不记（没交、收卷后才到且老师没算）。
  final PracticeRecord? record;

  /// 只在答错、且答案键可信（evidence = objective）时进错题本。
  final bool addMistake;

  static const none = ClassroomOutcome(record: null, addMistake: false);
}

/// 记录 ID 固定：同一节课同一道题只记一次（F 的 I7）。
String classroomRecordId(String lessonId, String itemId) =>
    'classroom:$lessonId:$itemId';

ProblemType problemTypeOf(cp.ProblemType type) => switch (type) {
  cp.ProblemType.choice => ProblemType.choice,
  cp.ProblemType.fill => ProblemType.fill,
  cp.ProblemType.solve => ProblemType.solve,
};

/// 课上的题 → 平板的题目对象（作答页、错题本共用）。配图要先下载到本机，路径由调用方给。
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
  // 判了分的题对错是 null：收卷后才到、老师没算——不记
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
