import '../../../shared/domain/enums.dart';
import 'kp_graph.dart';
import 'learning_repository.dart';
import 'learning_snapshot.dart';
import 'mastery_model.dart';
import 'practice_record.dart';

/// 学情服务：把一次作答记下来，并更新涉及的知识点。练习、讲题、复习都从这里进。
class LearningService {
  LearningService({
    required this._repository,
    required this.graph,
    required this.grade,
    required this._now,
    this.model = const MasteryModel(),
  });

  final LearningRepository _repository;
  final KpGraph graph;
  final Grade grade;
  final MasteryModel model;
  final DateTime Function() _now;

  /// 现在整张图谱上的学情。
  Future<LearningSnapshot> snapshot() async => LearningSnapshot(
    mastery: await _repository.loadMastery(),
    graph: graph,
    grade: grade,
    now: _now(),
    model: model,
  );

  /// 最近做过的题号：推题时不重复。
  Future<Set<String>> seenProblemIds({int limit = 500}) =>
      _repository.recentProblemIds(limit: limit);

  /// 同一道题在这段时间内只计一次证据：练习里答错了、马上让 AI 带着讲一遍，不能算两次。
  static const evidenceWindow = Duration(hours: 24);

  /// 记下一次作答。[PracticeRecord.kpIds] 里第一个是这道题主要考的知识点。
  ///
  /// 跳过的题只留记录（不再重复推），不更新学情；同一道题 [evidenceWindow] 内已经计过证据，
  /// 后面的作答不再重复计入（也不再留记录）。返回更新之后的快照。
  Future<LearningSnapshot> record(PracticeRecord record) async {
    if (record.outcome.counts &&
        await _repository.hasEvidenceFor(
          record.problemId,
          since: record.at.subtract(evidenceWindow),
        )) {
      return snapshot();
    }
    await _repository.addRecord(record);
    if (!record.outcome.counts) return snapshot();

    final kps = [
      for (final kp in record.kpIds)
        if (graph.contains(kp)) kp,
    ];
    if (kps.isEmpty) return snapshot();

    final current = await _repository.loadMastery();
    final updated = [
      for (final entry in model.weights(kps).entries)
        model.apply(
          current[entry.key],
          kpId: entry.key,
          prior: model.prior(
            student: grade,
            point: graph.byId(entry.key)!.grade,
          ),
          outcome: record.outcome,
          difficulty: record.difficulty,
          type: record.type,
          now: record.at,
          weight: entry.value,
        ),
    ];
    await _repository.saveMastery(updated);
    return snapshot();
  }
}
