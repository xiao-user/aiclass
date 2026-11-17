import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';
import 'practice_models.dart';

/// 推题请求：学生的年级和紧凑的学情摘要。选题策略在网关，所以这里不做任何排序。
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

  /// 请求里最多带几道错题（网关的上限）。
  static const maxWrong = 30;

  final Grade grade;

  /// 推哪一科（数学之外的科目，题全部来自网关按需出的题池）。
  final Subject subject;
  final List<KpMastery> mastery;
  final List<String> due;
  final Set<String> seen;
  final List<PracticeSetKind> kinds;

  /// 只有 [PracticeSetKind.chapter] 用：练哪个知识点。
  final String? kp;

  /// 只有 [PracticeSetKind.chapter] 用：练 [kp] 这一章里的哪个细分知识点（细则）。
  final String? skill;
  final int? size;

  /// 「换一组」时加一，得到不同的一组。
  final int seed;

  /// 别的科目：最近在这一科做错、之后还没做对的题（新的在前）。网关先推照着它们出的题
  /// （ai-protocol.md 4.11「跟着错题推」）；数学不带。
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

  /// 从当前学情创建请求：只带 [subject] 这一科的学情和到期复习。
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

/// 请网关按需出题（数学之外的科目，ai-protocol.md 4.11「别的科目：没题时 AI 出题」）：看这一章或一个细则
/// 没做过的题够不够，不够就排进出题队列。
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

  /// 从当前学情创建请求：带上这一章的掌握度（网关按它定出题的难度）。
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

  /// 请求里最多带几道做过的题（网关的上限）。
  static const maxSeen = 500;

  final Subject subject;
  final Grade grade;
  final String kp;

  /// 只看这一个细则；null 是这一章所有能出题的细则。
  final String? skill;
  final Set<String> seen;

  /// 最近在这一科做错、之后还没做对的题（新的在前）：网关照着它们出新题
  /// （ai-protocol.md 4.11「跟着错题出」）。
  final List<String> wrong;

  /// 这一章的掌握度（有作答证据才带）：网关按它定出题的难度。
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

/// 按需出题的进度：[ready] 是现在能用的道数，够 [need] 道就可以开始一组。
enum GenerateState { ready, generating, unavailable }

/// 出不了题的原因（`unavailable` 时）。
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

  /// 这次照着出的错题（最多 3 道，题号）：「正在出题」页列出它们。
  final List<String> focus;

  /// 够开始一组了（网关可能还在补后面的题）。
  bool get enough => ready >= need;
}

/// 逐题推题的请求（AI 精准学第一版，ai-protocol.md 4.11「逐题推题」）：只在「练这个细则」里用。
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

  /// 一组默认几题（和整章的组一样）。
  static const defaultSize = 6;

  /// 请求里最多带几个细则的学情、几道做过的题（网关的上限）。
  static const maxSkills = 200;
  static const maxSeen = 3000;

  final Grade grade;
  final String kp;
  final String skill;

  /// 细则的学情（目标细则和这一章里练过的细则）。
  final Map<String, SkillState> skills;

  /// 做过的题（全部历史）。
  final Set<String> seen;

  /// 这一组已经出过的题，按顺序。
  final List<String> done;
  final int size;
  final int seed;

  Map<String, dynamic> toJson() => {
    'grade': grade.name,
    'kp': kp,
    'skill': skill,
    // 带不完时先带目标细则、再带这一章的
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

/// 逐题推题的结果：下一题、这一组该停了，或者这个细则开不了逐题模式（照旧用 [PracticeRepository.recommend]）。
sealed class AdaptiveStep {
  const AdaptiveStep();
}

final class AdaptiveItem extends AdaptiveStep {
  const AdaptiveItem(this.problem, this.reason);

  /// 带 `b`、`skills`、`selection` 的题。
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

/// 判分时逐题模式多带的东西（都记进网关的判分记录；选题编号用来校准题目难度）。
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

/// 解析 `POST /v1/practice/next` 的响应。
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

/// 练习的网关接口（docs/tech/ai-protocol.md 4.11）。
///
/// 模拟服务和远程网关输出同一套数据，界面只有一条代码路径。
abstract interface class PracticeRepository {
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query);

  Future<List<KpBankStat>> kpStats();

  /// 一个知识点下的题目列表（章节页）。
  Future<ProblemPage> listProblems({
    required String kp,
    ProblemType? type,
    int? difficulty,
    int offset = 0,
    int limit = 30,
  });

  /// 按题号取题（没有答案和解析）；不存在或被屏蔽的不在结果里。
  Future<List<Problem>> problems(List<String> ids);

  /// 判分。标准答案和解析随这次响应下发。[predicted] 是选这道题时的预计答对率，网关用来校准难度；
  /// [context] 是逐题模式多带的（选题编号、提示、太快、第一次、用时）。
  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
    CheckContext? context,
  });

  /// 逐题推题：下一题，或者这一组该停了（ai-protocol.md 4.11「逐题推题」）。网关没开（404）或这个细则题不够时
  /// 是 [AdaptiveUnsupported]。
  Future<AdaptiveStep> nextProblem(AdaptiveQuery query);

  /// 数学之外的科目：看这一章或一个细则的题够不够，不够就让网关出（预先出时不等结果，开始练时轮询）。
  Future<GenerateStatus> generate(GenerateQuery query);

  /// 学生觉得这道题有问题（ai-protocol.md 4.11「举报」）。
  Future<void> report(String problemId, ProblemReportReason reason);

  /// 这一题的提示：[level] 1 方向、2 关键一步。不依赖讲题会话，不含答案。
  Future<PracticeHint> hint(String problemId, int level);
}
