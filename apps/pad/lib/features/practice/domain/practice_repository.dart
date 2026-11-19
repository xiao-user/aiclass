import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';
import 'practice_models.dart';

class RecommendQuery {
  const RecommendQuery({
    required this.grade,
    this.subject = Subject.math,
    this.mastery = const [],
    this.due = const [],
    this.seen = const {},
    this.kinds = const [PracticeSetKind.mixed],
    this.kp,
    this.skill,
    this.size,
    this.seed = 0,
    this.wrong = const [],
  });

  static const maxWrong = 30;

  final Grade grade;

  final Subject subject;
  final List<KpMastery> mastery;
  final List<String> due;
  final Set<String> seen;
  final List<PracticeSetKind> kinds;

  final String? kp;

  final String? skill;
  final int? size;

  final int seed;

  final List<String> wrong;

  Map<String, dynamic> toJson() => {
    if (subject != Subject.math) 'subject': subject.name,
    'grade': grade.name,
    'mastery': [
      for (final m in mastery) {'kp': m.kpId, 'theta': m.theta, 'n': m.n},
    ],
    'due': due,
    'seen': seen.take(500).toList(),
    'kinds': [for (final k in kinds) k.name],
    'kp': ?kp,
    'skill': ?skill,
    'size': ?size,
    'seed': seed,
    if (subject != Subject.math && wrong.isNotEmpty)
      'wrong': wrong.take(maxWrong).toList(),
  };

  factory RecommendQuery.from(
    LearningSnapshot snapshot, {
    required Set<String> seen,
    Subject subject = Subject.math,
    List<PracticeSetKind> kinds = const [PracticeSetKind.mixed],
    String? kp,
    String? skill,
    int? size,
    int seed = 0,
    List<String> wrong = const [],
  }) => RecommendQuery(
    grade: snapshot.grade,
    subject: subject,
    mastery: snapshot.forRequest(subject: subject),
    due: snapshot.dueFor(subject),
    seen: seen,
    kinds: kinds,
    kp: kp,
    skill: skill,
    size: size,
    seed: seed,
    wrong: wrong,
  );
}

class GenerateQuery {
  const GenerateQuery({
    required this.subject,
    required this.grade,
    required this.kp,
    this.skill,
    this.seen = const {},
    this.wrong = const [],
    this.mastery = const [],
  });

  factory GenerateQuery.from(
    LearningSnapshot snapshot, {
    required Subject subject,
    required String kp,
    String? skill,
    Set<String> seen = const {},
    List<String> wrong = const [],
  }) {
    final mastery = snapshot.mastery[kp];
    return GenerateQuery(
      subject: subject,
      grade: snapshot.grade,
      kp: kp,
      skill: skill,
      seen: seen,
      wrong: wrong,
      mastery: [if (mastery != null && mastery.hasEvidence) mastery],
    );
  }

  static const maxSeen = 500;

  final Subject subject;
  final Grade grade;
  final String kp;

  final String? skill;
  final Set<String> seen;

  final List<String> wrong;

  final List<KpMastery> mastery;

  Map<String, dynamic> toJson() => {
    'subject': subject.name,
    'grade': grade.name,
    'kp': kp,
    'skill': ?skill,
    'seen': seen.take(maxSeen).toList(),
    if (wrong.isNotEmpty) 'wrong': wrong.take(RecommendQuery.maxWrong).toList(),
    if (mastery.isNotEmpty)
      'mastery': [
        for (final m in mastery) {'kp': m.kpId, 'theta': m.theta, 'n': m.n},
      ],
  };
}

enum GenerateState { ready, generating, unavailable }

enum GenerateBlocker { cap, model, none, unknown }

class GenerateStatus {
  const GenerateStatus({
    required this.state,
    this.ready = 0,
    this.need = 3,
    this.reason,
    this.focus = const [],
  });

  factory GenerateStatus.fromJson(Map<String, dynamic> json) => GenerateStatus(
    state:
        GenerateState.values.asNameMap()[json['state']] ??
        GenerateState.unavailable,
    ready: (json['ready'] as num?)?.toInt() ?? 0,
    need: (json['need'] as num?)?.toInt() ?? 3,
    reason: GenerateBlocker.values.asNameMap()[json['reason']],
    focus: [
      for (final id in (json['focus'] as List?) ?? const []) id as String,
    ],
  );

  final GenerateState state;
  final int ready;
  final int need;
  final GenerateBlocker? reason;

  final List<String> focus;

  bool get enough => ready >= need;
}

class AdaptiveQuery {
  const AdaptiveQuery({
    required this.grade,
    required this.kp,
    required this.skill,
    this.skills = const {},
    this.seen = const {},
    this.done = const [],
    this.size = defaultSize,
    this.seed = 0,
  });

  static const defaultSize = 6;

  static const maxSkills = 200;
  static const maxSeen = 3000;

  final Grade grade;
  final String kp;
  final String skill;

  final Map<String, SkillState> skills;

  final Set<String> seen;

  final List<String> done;
  final int size;
  final int seed;

  Map<String, dynamic> toJson() => {
    'grade': grade.name,
    'kp': kp,
    'skill': skill,
    'skills': [
      for (final entry in _skillsByRelevance().take(maxSkills))
        entry.value.toJson(entry.key),
    ],
    'seen': seen.take(maxSeen).toList(),
    'done': done,
    'size': size,
    'seed': seed,
  };

  Iterable<MapEntry<String, SkillState>> _skillsByRelevance() {
    bool inChapter(String id) => id != skill && id.startsWith('$kp.');
    return [
      ...skills.entries.where((e) => e.key == skill),
      ...skills.entries.where((e) => inChapter(e.key)),
      ...skills.entries.where((e) => e.key != skill && !inChapter(e.key)),
    ];
  }
}

sealed class AdaptiveStep {
  const AdaptiveStep();
}

final class AdaptiveItem extends AdaptiveStep {
  const AdaptiveItem(this.problem, this.reason);

  final PlannedProblem problem;
  final PlanReason reason;
}

final class AdaptiveStopped extends AdaptiveStep {
  const AdaptiveStopped(this.reason);

  final AdaptiveStopReason reason;
}

final class AdaptiveUnsupported extends AdaptiveStep {
  const AdaptiveUnsupported();
}

class CheckContext {
  const CheckContext({
    this.selection,
    this.hinted,
    this.fast,
    this.first,
    this.durationMs,
  });

  final String? selection;
  final bool? hinted;
  final bool? fast;
  final bool? first;
  final int? durationMs;

  Map<String, dynamic> toJson() => {
    'selection': ?selection,
    'hinted': ?hinted,
    'fast': ?fast,
    'first': ?first,
    'durationMs': ?durationMs,
  };
}

AdaptiveStep adaptiveStepFromJson(Map<String, dynamic> json) {
  switch (json['action']) {
    case 'item':
      final problem = PlannedProblem.fromJson(
        json['problem'] as Map<String, dynamic>,
      ).copyWith(selection: json['selection'] as String?);
      return AdaptiveItem(
        problem,
        PlanReason.fromJson(json['reason'] as Map<String, dynamic>),
      );
    case 'stop':
      return AdaptiveStopped(
        AdaptiveStopReason.fromWire(json['stop'] as String?),
      );
    default:
      return const AdaptiveUnsupported();
  }
}

class ProblemPage {
  const ProblemPage({required this.total, required this.problems});

  final int total;
  final List<Problem> problems;
}

abstract interface class PracticeRepository {
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query);

  Future<List<KpBankStat>> kpStats();

  Future<ProblemPage> listProblems({
    required String kp,
    ProblemType? type,
    int? difficulty,
    int offset = 0,
    int limit = 30,
  });

  Future<List<Problem>> problems(List<String> ids);

  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
    CheckContext? context,
  });

  Future<AdaptiveStep> nextProblem(AdaptiveQuery query);

  Future<GenerateStatus> generate(GenerateQuery query);

  Future<void> report(String problemId, ProblemReportReason reason);

  Future<PracticeHint> hint(String problemId, int level);
}
