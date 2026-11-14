import '../../../shared/domain/enums.dart';
import 'elo_model.dart';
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

  /// 细则的学情（AI 精准学第一版的逐题模式用）：由带细则标签的作答记录按时间重放（[EloModel.replay]），
  /// 不另存一份。没练过的细则不在结果里，起点是年级先验（[skillPrior]）。
  Future<Map<String, SkillState>> skillStates() async => EloModel.replay(
    await _repository.skillRecords(),
    prior: skillPrior,
    now: _now(),
  );

  /// 没练过的细则从哪里起步：它所在章的年级先验（和章的掌握度同一个函数）。
  double skillPrior(String skill) => model.prior(
    student: grade,
    point: graph.byId(skill.split('.').first)?.grade ?? grade,
  );

  /// 同一道题在这段时间内只计一次证据：练习里答错了、马上让 AI 带着讲一遍，不能算两次。
  static const evidenceWindow = Duration(hours: 24);

  // 串行应用证据，避免讲题完成与返回练习同时写入时互相覆盖。
  Future<void> _pending = Future.value();

  /// 每次活动都保存；同题窗口去重只影响掌握证据。相同活动 ID 重试是幂等的。
  Future<LearningSnapshot> record(PracticeRecord record) {
    final result = _pending.then((_) => _record(record));
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<LearningSnapshot> _record(PracticeRecord record) async {
    if (await _repository.recordById(record.id) != null) return snapshot();
    final apply =
        record.outcome.counts &&
        record.evidenceKind != EvidenceKind.activityOnly &&
        !await _repository.hasEvidenceFor(
          record.problemId,
          since: record.at.subtract(evidenceWindow),
          kind: record.evidenceKind,
        );
    if (!apply) {
      await _repository.saveActivity(
        record.copyWith(evidenceApplied: false),
        const [],
      );
      return snapshot();
    }

    final kps = [
      for (final kp in record.kpIds)
        if (graph.contains(kp)) kp,
    ];
    if (kps.isEmpty) {
      await _repository.saveActivity(
        record.copyWith(evidenceApplied: false),
        const [],
      );
      return snapshot();
    }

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
          weight:
              entry.value *
              (record.evidenceKind == EvidenceKind.selfAssessment ? 0.25 : 1),
          objective: record.evidenceKind == EvidenceKind.objective,
        ),
    ];
    await _repository.saveActivity(
      record.copyWith(evidenceApplied: true),
      updated,
    );
    return snapshot();
  }
}
