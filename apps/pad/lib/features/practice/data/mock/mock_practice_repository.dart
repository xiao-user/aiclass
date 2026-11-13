import 'dart:math' as math;

import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/problem.dart';
import '../../../learning/learning.dart';
import '../../domain/practice_models.dart';
import '../../domain/practice_repository.dart';
import 'mock_practice_bank.dart';

/// 模拟练习服务：没有网关时（`USE_MOCK`）演示和测试用。输出和远程网关同一套数据；
/// 选题只是一个简化版本（先练最弱的知识点），真正的策略在网关里
/// （services/ai-gateway/src/aigateway/practice/policy.py）。
class MockPracticeRepository implements PracticeRepository {
  MockPracticeRepository({
    this.latency = const Duration(milliseconds: 250),
    this._bank = mockBank,
    this._pool = mockGeneratedItems,
  });

  final Duration latency;
  final List<MockEntry> _bank;

  /// 模拟题池：AI 出的题，只在题库的题不够时出现（和网关一样题库题优先）；题库概况和题目列表里没有它们。
  final List<MockEntry> _pool;
  static const _model = MasteryModel();

  Future<void> _wait() =>
      latency == Duration.zero ? Future.value() : Future.delayed(latency);

  MockEntry? _byId(String id) {
    for (final e in [..._bank, ..._pool]) {
      if (e.id == id) return e;
    }
    return null;
  }

  @override
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query) async {
    await _wait();
    final view = _View(query);
    final sets = <PracticeSetPlan>[];
    for (final kind in query.kinds) {
      final plan = switch (kind) {
        PracticeSetKind.mixed => _mixed(view),
        PracticeSetKind.challenge => _challenge(view),
        PracticeSetKind.chapter => _chapter(view),
        PracticeSetKind.diagnostic => _diagnostic(view),
      };
      if (plan != null) sets.add(plan);
    }
    return sets;
  }

  PracticeSetPlan? _mixed(_View view) {
    final kps = view.eligibleKps(_bank);
    if (kps.isEmpty) return null;
    // 先练证据里最弱的；都没练过就从当前年级里挑一个，「换一组」换下一个
    final known = [
      for (final kp in kps)
        if (view.hasEvidence(kp)) kp,
    ]..sort((a, b) => view.mastery(a).compareTo(view.mastery(b)));
    final unknown = [
      for (final kp in kps)
        if (!view.hasEvidence(kp)) kp,
    ];
    final candidates = known.isNotEmpty ? known : unknown;
    final focus = candidates[view.query.seed % candidates.length];
    final size = view.query.size ?? 6;

    final picked = <MockEntry>[
      ..._pickFor(view, focus, size - 2),
      for (final kp in kps.where((k) => k != focus)) ..._pickFor(view, kp, 1),
    ].take(size).toList();
    if (picked.isEmpty) return null;
    return _plan(
      view,
      kind: PracticeSetKind.mixed,
      focus: focus,
      entries: picked,
      reasons: [
        PlanReason(
          code: view.hasEvidence(focus) ? ReasonCode.weak : ReasonCode.probe,
          kp: focus,
          mastery: view.hasEvidence(focus) ? view.percent(focus) : null,
        ),
      ],
    );
  }

  PracticeSetPlan? _challenge(_View view) {
    final solid = [
      for (final kp in view.eligibleKps(_bank))
        if (view.evidence(kp) >= 2 && view.mastery(kp) >= 0.7) kp,
    ]..sort((a, b) => view.mastery(b).compareTo(view.mastery(a)));
    if (solid.isEmpty) return null;
    final focus = solid.first;
    final entries = [..._pickFor(view, focus, 5, hardestFirst: true)];
    if (entries.isEmpty) return null;
    return _plan(
      view,
      kind: PracticeSetKind.challenge,
      focus: focus,
      entries: entries,
      reasons: [
        PlanReason(
          code: ReasonCode.challenge,
          kp: focus,
          mastery: view.percent(focus),
        ),
      ],
    );
  }

  PracticeSetPlan? _chapter(_View view) {
    final kp = view.query.kp;
    if (kp == null) return null;
    final skill = view.query.skill;
    if (skill != null && skill.startsWith('$kp.')) {
      final plan = _skillSet(view, kp, skill, view.query.size ?? 6);
      if (plan != null) return plan;
    }
    final entries = _pickFor(view, kp, view.query.size ?? 6);
    if (entries.isEmpty) return null;
    return _plan(
      view,
      kind: PracticeSetKind.chapter,
      focus: kp,
      entries: entries,
      reasons: [
        PlanReason(
          code: view.hasEvidence(kp) ? ReasonCode.weak : ReasonCode.probe,
          kp: kp,
          mastery: view.hasEvidence(kp) ? view.percent(kp) : null,
        ),
      ],
    );
  }

  /// 「练这个细则」：这一章没做过的题分三层——主要考它的、解答里用到它的、其余的，先后顺序和网关一样
  /// （简化版：每一层里从易到难，不按学生水平挑）。这一章里没有（没做过的）题标着它时返回 null，按整章选题。
  PracticeSetPlan? _skillSet(_View view, String kp, String skill, int size) {
    final fresh = _pickFor(view, kp, _bank.length + _pool.length);
    final core = [
      for (final e in fresh)
        if (e.skill == skill) e,
    ];
    final used = [
      for (final e in fresh)
        if (e.skill != skill && e.uses.contains(skill)) e,
    ];
    final rest = [
      for (final e in fresh)
        if (e.skill != skill && !e.uses.contains(skill)) e,
    ];
    final picked = [...core, ...used, ...rest].take(math.max(size, 0)).toList();
    final matched = picked
        .where((e) => e.skill == skill || e.uses.contains(skill))
        .length;
    if (matched == 0) return null;
    return _plan(
      view,
      kind: PracticeSetKind.chapter,
      focus: kp,
      entries: picked,
      keepOrder: true,
      skill: skill,
      skillMatched: matched,
      reasons: [
        PlanReason(
          code: ReasonCode.skill,
          kp: kp,
          skill: skill,
          mastery: view.percent(kp),
        ),
      ],
    );
  }

  PracticeSetPlan? _diagnostic(_View view) {
    final entries = <MockEntry>[];
    for (final kp in view.eligibleKps(_bank)) {
      // 摸底：每个知识点一道，难度居中
      final options = _bank.where((e) => e.kp == kp).toList()
        ..sort(
          (a, b) =>
              (a.difficulty - 2).abs().compareTo((b.difficulty - 2).abs()),
        );
      if (options.isNotEmpty) entries.add(options.first);
    }
    final size = view.query.size ?? 6;
    if (entries.isEmpty) return null;
    return _plan(
      view,
      kind: PracticeSetKind.diagnostic,
      focus: entries.first.kp,
      entries: entries.take(size).toList(),
      reasons: const [PlanReason(code: ReasonCode.diagnostic)],
    );
  }

  /// 这个知识点下还没做过的题，从简单到难（[hardestFirst] 时反过来）；题库的题在前，题池里 AI 出的题排在后面。
  List<MockEntry> _pickFor(
    _View view,
    String kp,
    int count, {
    bool hardestFirst = false,
  }) {
    List<MockEntry> fresh(List<MockEntry> from) {
      final rows = [
        for (final e in from)
          if (e.kp == kp && !view.query.seen.contains(e.id)) e,
      ]..sort((a, b) => a.difficulty.compareTo(b.difficulty));
      return hardestFirst ? rows.reversed.toList() : rows;
    }

    final ordered = [...fresh(_bank), ...fresh(_pool)];
    return ordered.take(math.max(count, 0)).toList();
  }

  PracticeSetPlan _plan(
    _View view, {
    required PracticeSetKind kind,
    required String focus,
    required List<MockEntry> entries,
    required List<PlanReason> reasons,
    String? skill,
    int skillMatched = 0,

    /// true：按给定的顺序（细则的组：标着细则的在前）；默认从易到难。
    bool keepOrder = false,
  }) {
    final sorted = keepOrder
        ? entries
        : ([...entries]..sort((a, b) => a.difficulty.compareTo(b.difficulty)));
    final problems = [
      for (final e in sorted)
        PlannedProblem(
          id: e.id,
          kpIds: [e.kp],
          focusKp: e.kp,
          difficulty: e.difficulty,
          type: e.type,
          role: e.kp == focus
              ? (view.hasEvidence(e.kp) ? PlanRole.focus : PlanRole.probe)
              : PlanRole.probe,
          predicted: _model.successProbability(
            theta: view.theta(e.kp),
            difficulty: e.difficulty,
            type: e.type,
          ),
          origin: e.origin,
        ),
    ];
    final average = problems.isEmpty
        ? 0.0
        : problems.fold<double>(0, (sum, p) => sum + p.predicted) /
              problems.length;
    return PracticeSetPlan(
      id: 'mock-${kind.name}${skill == null ? '' : ':$skill'}-${view.query.seed}-${entries.first.id}',
      kind: kind,
      focusKp: focus,
      predictedSuccess: average,
      reasons: reasons,
      problems: problems,
      skill: skill,
      skillMatched: skillMatched,
    );
  }

  @override
  Future<List<KpBankStat>> kpStats() async {
    await _wait();
    return [
      for (final kp in mockBankGrades.keys)
        _stat(kp, _bank.where((e) => e.kp == kp).toList()),
    ];
  }

  KpBankStat _stat(String kp, List<MockEntry> entries) => KpBankStat(
    kp: kp,
    total: entries.length,
    choice: entries.where((e) => e.type == ProblemType.choice).length,
    fill: entries.where((e) => e.type == ProblemType.fill).length,
    solve: entries.where((e) => e.type == ProblemType.solve).length,
    d1: entries.where((e) => e.difficulty == 1).length,
    d2: entries.where((e) => e.difficulty == 2).length,
    d3: entries.where((e) => e.difficulty == 3).length,
  );

  @override
  Future<ProblemPage> listProblems({
    required String kp,
    ProblemType? type,
    int? difficulty,
    int offset = 0,
    int limit = 30,
  }) async {
    await _wait();
    final matching = [
      for (final e in _bank)
        if (e.kp == kp &&
            (type == null || e.type == type) &&
            (difficulty == null || e.difficulty == difficulty))
          e,
    ];
    return ProblemPage(
      total: matching.length,
      problems: [
        for (final e in matching.skip(offset).take(limit)) _problem(e),
      ],
    );
  }

  @override
  Future<List<Problem>> problems(List<String> ids) async {
    await _wait();
    return [
      for (final id in ids)
        if (_byId(id) case final entry?) _problem(entry),
    ];
  }

  Problem _problem(MockEntry e) => Problem(
    id: e.id,
    grade: mockBankGrades[e.kp],
    type: e.type,
    stem: e.stem,
    options: [
      for (var i = 0; i < e.options.length; i++)
        ProblemOption(key: String.fromCharCode(0x61 + i), text: e.options[i]),
    ],
    knowledgePointIds: [e.kp],
    bankHit: true,
    origin: e.origin,
    answerStatus: e.origin == ProblemOrigin.ai ? 'verified' : null,
  );

  @override
  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
  }) async {
    await _wait();
    final e = _byId(problemId);
    if (e == null) {
      throw ArgumentError.value(problemId, 'problemId', '模拟题库里没有这道题');
    }
    final correct = switch (e.type) {
      ProblemType.choice =>
        answer.kind == AnswerKind.choice &&
            answer.value.toLowerCase() == e.answer,
      _ => _sameNumber(answer.value, e.answer),
    };
    final label = e.type == ProblemType.choice
        ? '${e.answer.toUpperCase()}. ${e.options[e.answer.codeUnitAt(0) - 0x61]}'
        : '\$${e.answer}\$';
    return CheckResult(
      correct: correct,
      answerLabel: label,
      solution: e.solution,
      kpIds: [e.kp],
      difficulty: e.difficulty,
      origin: e.origin,
    );
  }

  /// 模拟服务不记举报，也不下架题。
  @override
  Future<void> report(String problemId, ProblemReportReason reason) async {
    await _wait();
    if (_byId(problemId) == null) {
      throw ArgumentError.value(problemId, 'problemId', '模拟题库里没有这道题');
    }
  }

  @override
  Future<PracticeHint> hint(String problemId, int level) async {
    await _wait();
    final e = _byId(problemId);
    if (e == null) {
      throw ArgumentError.value(problemId, 'problemId', '模拟题库里没有这道题');
    }
    final hints = mockHints[e.kp];
    final index = level <= 1 ? 0 : 1;
    return PracticeHint(
      level: index + 1,
      hint: hints != null
          ? hints[index]
          : index == 0
          ? r'先把题目里的已知条件和要求的量分别圈出来，再想想它们之间有什么关系。'
          : r'把已知条件一条一条写出来，先求出一个中间量，再往下走。',
    );
  }

  static bool _sameNumber(String student, String expected) {
    final a = _parseNumber(student);
    final b = _parseNumber(expected);
    return a != null && b != null && (a - b).abs() <= 1e-6;
  }

  /// 模拟版的数值解析：整数、小数、`a/b` 分数，容忍空格和全角负号。
  static double? _parseNumber(String raw) {
    final text = raw.replaceAll(RegExp(r'\s'), '').replaceAll('−', '-');
    final fraction = text.split('/');
    if (fraction.length == 2) {
      final top = double.tryParse(fraction[0]);
      final bottom = double.tryParse(fraction[1]);
      return top == null || bottom == null || bottom == 0 ? null : top / bottom;
    }
    return double.tryParse(text);
  }
}

/// 一次推题请求里的学情视图（模拟版：没有前置关系，只看掌握度）。
class _View {
  _View(this.query) : _mastery = {for (final m in query.mastery) m.kpId: m};

  final RecommendQuery query;
  final Map<String, KpMastery> _mastery;
  static const _model = MasteryModel();

  bool hasEvidence(String kp) => (_mastery[kp]?.n ?? 0) > 0;

  double evidence(String kp) => _mastery[kp]?.n ?? 0;

  double theta(String kp) =>
      _mastery[kp]?.theta ??
      _model.prior(
        student: query.grade,
        point: mockBankGrades[kp] ?? query.grade,
      );

  double mastery(String kp) => sigmoid(theta(kp));

  int percent(String kp) => (mastery(kp) * 100).round();

  /// 当前年级和更低年级、并且有题的知识点（按教材顺序）。
  List<String> eligibleKps(List<MockEntry> bank) => [
    for (final entry in mockBankGrades.entries)
      if (entry.value.index <= query.grade.index &&
          bank.any((e) => e.kp == entry.key))
        entry.key,
  ];
}
