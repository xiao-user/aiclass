import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';
import 'practice_models.dart';

/// 推题请求：学生的年级和紧凑的学情摘要。选题策略在网关，所以这里不做任何排序。
class RecommendQuery {
  const RecommendQuery({
    required this.grade,
    this.mastery = const [],
    this.due = const [],
    this.seen = const {},
    this.kinds = const [PracticeSetKind.mixed],
    this.kp,
    this.skill,
    this.size,
    this.seed = 0,
  });

  final Grade grade;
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

  Map<String, dynamic> toJson() => {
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
  };

  /// 从当前学情创建请求。
  factory RecommendQuery.from(
    LearningSnapshot snapshot, {
    required Set<String> seen,
    List<PracticeSetKind> kinds = const [PracticeSetKind.mixed],
    String? kp,
    String? skill,
    int? size,
    int seed = 0,
  }) => RecommendQuery(
    grade: snapshot.grade,
    mastery: snapshot.forRequest(),
    due: snapshot.due,
    seen: seen,
    kinds: kinds,
    kp: kp,
    skill: skill,
    size: size,
    seed: seed,
  );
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

  /// 判分。标准答案和解析随这次响应下发。[predicted] 是选这道题时的预计答对率，网关用来校准难度。
  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
  });

  /// 学生觉得这道题有问题（ai-protocol.md 4.11「举报」）。
  Future<void> report(String problemId, ProblemReportReason reason);

  /// 这一题的提示：[level] 1 方向、2 关键一步。不依赖讲题会话，不含答案。
  Future<PracticeHint> hint(String problemId, int level);
}
