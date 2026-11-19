import '../../../shared/domain/enums.dart';
import 'elo_model.dart';
import 'kp_graph.dart';
import 'learning_repository.dart';
import 'learning_snapshot.dart';
import 'mastery_model.dart';
import 'practice_record.dart';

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

  Future<LearningSnapshot> snapshot() async => LearningSnapshot(
    mastery: await _repository.loadMastery(),
    graph: graph,
    grade: grade,
    now: _now(),
    model: model,
  );

  Future<Set<String>> seenProblemIds({int limit = 500}) =>
      _repository.recentProblemIds(limit: limit);

  Future<List<String>> wrongProblemIds({
    Subject? subject,
    int limit = 30,
  }) async {
    final records = await _repository.recentRecords(limit: 500);
    final decided = <String>{};
    final wrong = <String>[];
    for (final r in records) {
      if (r.outcome == PracticeOutcome.skipped || !decided.add(r.problemId)) {
        continue;
      }
      final missed =
          r.outcome == PracticeOutcome.wrong ||
          r.outcome == PracticeOutcome.tutored;
      if (!missed) continue;
      if (subject != null &&
          !r.kpIds.any((kp) => graph.subjectOf(kp) == subject)) {
        continue;
      }
      wrong.add(r.problemId);
      if (wrong.length >= limit) break;
    }
    return wrong;
  }

  Future<Map<String, SkillState>> skillStates() async => EloModel.replay(
    await _repository.skillRecords(),
    prior: skillPrior,
    now: _now(),
  );

  double skillPrior(String skill) => model.prior(
    student: grade,
    point: graph.byId(skill.split('.').first)?.grade ?? grade,
  );

  static const evidenceWindow = Duration(hours: 24);

  Future<void> _pending = Future.value();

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
