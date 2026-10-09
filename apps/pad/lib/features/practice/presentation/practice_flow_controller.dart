import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../../review/review.dart';
import '../data/practice_providers.dart';
import '../domain/practice_models.dart';
import '../domain/practice_session.dart';

/// 一道题所处的阶段。
enum QuestionPhase {
  /// 学生在作答。
  answering,

  /// 已提交，等网关判分。
  checking,

  /// 判完了，底部反馈条在显示。
  feedback,
}

/// 一组练习的界面状态。
sealed class PracticeFlow {
  const PracticeFlow();
}

/// 没有进行中的一组。
final class FlowIdle extends PracticeFlow {
  const FlowIdle();
}

/// 正在取这一组的题。
final class FlowLoading extends PracticeFlow {
  const FlowLoading(this.plan);

  final PracticeSetPlan plan;
}

/// 取题失败：可以重试。
final class FlowFailed extends PracticeFlow {
  const FlowFailed(this.plan, this.error);

  final PracticeSetPlan plan;
  final AppException error;
}

/// 做题中。
final class FlowActive extends PracticeFlow {
  const FlowActive({
    required this.session,
    required this.bodies,
    required this.index,
    required this.phase,
    required this.shownAt,
    this.draft,
    this.check,
    this.error,
  });

  final PracticeSession session;

  /// 题目内容（没有答案），按题号。
  final Map<String, Problem> bodies;
  final int index;
  final QuestionPhase phase;
  final DateTime shownAt;

  /// 学生选的 / 填的，还没提交。
  final PlayerAnswer? draft;

  /// 判分结果（反馈阶段才有）。
  final CheckResult? check;

  /// 判分没成功（断网了之类）：输入还在，可以再点「检查」。
  final AppException? error;

  PlannedProblem get planned => session.plan.problems[index];

  Problem get problem => bodies[planned.id]!;

  int get total => session.size;

  bool get isLast => index + 1 >= total;

  bool get canSubmit =>
      phase == QuestionPhase.answering &&
      draft != null &&
      draft!.value.trim().isNotEmpty;

  /// 最近连续答错 3 题：该换个思路了（降低难度、先补前置）。
  bool get struggling {
    final answers = session.answers;
    if (answers.length < 3) return false;
    return answers
        .skip(answers.length - 3)
        .every((a) => a.outcome == PracticeOutcome.wrong);
  }

  FlowActive copyWith({
    PracticeSession? session,
    int? index,
    QuestionPhase? phase,
    DateTime? shownAt,
    PlayerAnswer? Function()? draft,
    CheckResult? Function()? check,
    AppException? Function()? error,
  }) => FlowActive(
    session: session ?? this.session,
    bodies: bodies,
    index: index ?? this.index,
    phase: phase ?? this.phase,
    shownAt: shownAt ?? this.shownAt,
    draft: draft == null ? this.draft : draft(),
    check: check == null ? this.check : check(),
    error: error == null ? this.error : error(),
  );
}

/// 做完了：小结。
final class FlowDone extends PracticeFlow {
  const FlowDone(this.result);

  final PracticeResult result;
}

final practiceFlowProvider =
    NotifierProvider<PracticeFlowController, PracticeFlow>(
      PracticeFlowController.new,
    );

/// 一组练习的状态机：取题 → 逐题"作答 → 判分 → 反馈" → 小结。
///
/// 每答完一题立即保存（杀进程也能接着做）；掌握度在每题判分后马上更新。
class PracticeFlowController extends Notifier<PracticeFlow> {
  static const _maxDurationMs = 30 * 60 * 1000;

  bool _busy = false;

  /// 今天（这次打开 App 以来）做完了几组：连着做到第 3 组提醒休息。
  int _setsToday = 0;
  String? _setsDay;

  @override
  PracticeFlow build() => const FlowIdle();

  /// 开始一组新的练习。
  Future<void> start(PracticeSetPlan plan) => _begin(plan);

  /// 接着做没做完的那一组。
  Future<void> resume(PracticeSession session) =>
      _begin(session.plan, resume: session);

  /// 取题失败之后重试。
  Future<void> retry() async {
    final s = state;
    if (s is FlowFailed) await _begin(s.plan);
  }

  Future<void> _begin(PracticeSetPlan plan, {PracticeSession? resume}) async {
    // await 之后页面可能已经关了，依赖都先取好
    final repository = ref.read(practiceRepositoryProvider);
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final analytics = ref.read(analyticsProvider);
    final now = ref.read(clockProvider).now();

    state = FlowLoading(plan);
    try {
      final service = await servicePromise;
      final snapshot = await service.snapshot();
      final answered = resume?.answers.length ?? 0;
      final remaining = plan.problems.skip(answered).toList();
      final bodies = await repository.problems([
        for (final p in remaining) p.id,
      ]);
      if (!ref.mounted) return;

      final byId = {for (final p in bodies) p.id: p};
      // 取不到的题（网关屏蔽或下线了）直接去掉，不占位置
      final playable = [
        for (final p in remaining)
          if (byId.containsKey(p.id)) p,
      ];
      if (playable.isEmpty) {
        throw const ContentUnavailableException('no playable problems');
      }
      final effective = plan.copyWith(
        problems: [...plan.problems.take(answered), ...playable],
      );
      final session =
          resume?.copyWith(plan: effective) ??
          PracticeSession(
            id: plan.id,
            plan: effective,
            startedAt: now,
            before: [
              for (final m in snapshot.mastery.values)
                if (m.hasEvidence) m,
            ],
          );
      await sessions.save(session);
      if (!ref.mounted) return;
      state = FlowActive(
        session: session,
        bodies: byId,
        index: answered,
        phase: QuestionPhase.answering,
        shownAt: now,
      );
      analytics.track(
        resume == null ? 'practice_set_start' : 'practice_resume',
        {
          'kind': plan.kind.name,
          'size': effective.size,
          'kp_count': effective.kpIds.length,
          'predicted_success': plan.predictedSuccess,
        },
      );
    } catch (error) {
      if (ref.mounted) state = FlowFailed(plan, AppException.from(error));
    }
  }

  /// 选了 / 填了答案（还没提交）。传 null 表示清空。
  void select(PlayerAnswer? answer) {
    final s = state;
    if (s is! FlowActive || s.phase != QuestionPhase.answering) return;
    state = s.copyWith(draft: () => answer, error: () => null);
  }

  /// 提交当前答案，等网关判分。
  Future<void> submit() async {
    final s = state;
    if (s is! FlowActive || !s.canSubmit || _busy) return;
    _busy = true;
    final repository = ref.read(practiceRepositoryProvider);
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final mistakes = ref.read(mistakeRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final clock = ref.read(clockProvider);
    final planned = s.planned;
    final problem = s.problem;
    final draft = s.draft!;

    state = s.copyWith(phase: QuestionPhase.checking, error: () => null);
    try {
      final CheckResult result;
      try {
        result = await repository.check(planned.id, draft);
      } catch (error) {
        // 保留输入，学生可以再点一次「检查」
        if (_isCurrent(s)) {
          state = s.copyWith(
            phase: QuestionPhase.answering,
            error: () => AppException.from(error),
          );
        }
        return;
      }

      final now = clock.now();
      final outcome = result.correct
          ? PracticeOutcome.independent
          : PracticeOutcome.wrong;
      final kps = orderedKps(
        result.kpIds.isEmpty ? planned.kpIds : result.kpIds,
        planned.focusKp,
      );
      final durationMs = now
          .difference(s.shownAt)
          .inMilliseconds
          .clamp(0, _maxDurationMs);

      // 答错的题进错题本（同一道题已经在本子里就不重复加）
      final addedMistake =
          !result.correct &&
          await _addMistake(mistakes, problem, result, kps, now);

      final answer = SessionAnswer(
        problemId: planned.id,
        outcome: outcome,
        kpIds: kps,
        difficulty: result.difficulty,
        durationMs: durationMs,
        answerLabel: result.answerLabel,
        addedToMistakes: addedMistake,
      );
      final session = s.session.copyWith(
        answers: [...s.session.answers, answer],
      );
      // 先存：马上退出，这一题的结果也不会丢
      await sessions.save(session);
      final service = await servicePromise;
      await service.record(
        PracticeRecord(
          id: newId(),
          problemId: planned.id,
          kpIds: kps,
          outcome: outcome,
          difficulty: result.difficulty,
          type: planned.type,
          source: sourceOfKind(session.plan.kind),
          at: now,
          setId: session.id,
          durationMs: durationMs,
        ),
      );
      analytics.track('practice_answer', {
        'correct': result.correct,
        'source': session.plan.kind.name,
        'difficulty': result.difficulty,
        'duration_s': durationMs ~/ 1000,
        'hint_level': 0,
      });
      if (_isCurrent(s)) {
        state = s.copyWith(
          session: session,
          phase: QuestionPhase.feedback,
          check: () => result,
          error: () => null,
        );
      }
    } finally {
      _busy = false;
    }
  }

  /// 这道题没法做（题目显示不出来之类）或学生选择跳过：不计入掌握度，也不会再推给他。
  Future<void> skip() async {
    final s = state;
    if (s is! FlowActive || s.phase == QuestionPhase.checking || _busy) return;
    _busy = true;
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final clock = ref.read(clockProvider);
    try {
      final now = clock.now();
      final planned = s.planned;
      final durationMs = now
          .difference(s.shownAt)
          .inMilliseconds
          .clamp(0, _maxDurationMs);
      final answer = SessionAnswer(
        problemId: planned.id,
        outcome: PracticeOutcome.skipped,
        kpIds: planned.kpIds,
        difficulty: planned.difficulty,
        durationMs: durationMs,
      );
      final session = s.session.copyWith(
        answers: [...s.session.answers, answer],
      );
      await sessions.save(session);
      final service = await servicePromise;
      await service.record(
        PracticeRecord(
          id: newId(),
          problemId: planned.id,
          kpIds: planned.kpIds,
          outcome: PracticeOutcome.skipped,
          difficulty: planned.difficulty,
          type: planned.type,
          source: sourceOfKind(session.plan.kind),
          at: now,
          setId: session.id,
          durationMs: durationMs,
        ),
      );
      if (_isCurrent(s)) await _advance(s.copyWith(session: session));
    } finally {
      _busy = false;
    }
  }

  /// 「AI 带我做」回来了。证据由讲题那边记（讲完就记），这里只把这道题标成已做，
  /// 进度条上按讲题的结果上色；没讲完就退出的，算跳过。
  Future<void> tutorReturned({
    required bool completed,
    bool solved = false,
    int maxHintLevel = 0,
    int wrongAttempts = 0,
  }) async {
    final s = state;
    if (s is! FlowActive || s.phase == QuestionPhase.checking || _busy) return;
    _busy = true;
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final clock = ref.read(clockProvider);
    try {
      final now = clock.now();
      final planned = s.planned;
      final outcome = completed
          ? PracticeOutcome.fromTutor(
              solved: solved,
              maxHintLevel: maxHintLevel,
              wrongAttempts: wrongAttempts,
            )
          : PracticeOutcome.skipped;
      final durationMs = now
          .difference(s.shownAt)
          .inMilliseconds
          .clamp(0, _maxDurationMs);
      final answer = SessionAnswer(
        problemId: planned.id,
        outcome: outcome,
        kpIds: planned.kpIds,
        difficulty: planned.difficulty,
        durationMs: durationMs,
      );
      final session = s.session.copyWith(
        answers: [...s.session.answers, answer],
      );
      await sessions.save(session);
      if (_isCurrent(s)) await _advance(s.copyWith(session: session));
    } finally {
      _busy = false;
    }
  }

  /// 反馈条上的「继续」。
  Future<void> next() async {
    final s = state;
    if (s is! FlowActive || s.phase != QuestionPhase.feedback || _busy) return;
    _busy = true;
    try {
      await _advance(s);
    } finally {
      _busy = false;
    }
  }

  Future<void> _advance(FlowActive s) async {
    if (s.session.isComplete) return _finish(s);
    if (!ref.mounted) return;
    state = FlowActive(
      session: s.session,
      bodies: s.bodies,
      index: s.session.answers.length,
      phase: QuestionPhase.answering,
      shownAt: ref.read(clockProvider).now(),
    );
  }

  Future<void> _finish(FlowActive s) async {
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final analytics = ref.read(analyticsProvider);
    final now = ref.read(clockProvider).now();

    final service = await servicePromise;
    final after = await service.snapshot();
    final before = LearningSnapshot(
      mastery: {for (final m in s.session.before) m.kpId: m},
      graph: service.graph,
      grade: service.grade,
      now: s.session.startedAt,
      model: service.model,
    );
    final answers = s.session.answers;
    final changes = after.changesSince(before, [
      for (final a in answers)
        if (a.outcome.counts) ...a.kpIds,
    ])..sort(_byImportance);

    // 暴露出的最薄弱的点：有答错的知识点里，做完之后掌握度最低的
    final missed = {
      for (final a in answers)
        if (a.outcome == PracticeOutcome.wrong) ...a.kpIds.take(1),
    };
    String? weakKp;
    var lowest = double.infinity;
    for (final kp in missed) {
      final m = after.masteryOf(kp);
      if (m != null && m < lowest) {
        lowest = m;
        weakKp = kp;
      }
    }

    final session = s.session.copyWith(finishedAt: now);
    if (_setsDay != now.dateKey) {
      _setsDay = now.dateKey;
      _setsToday = 0;
    }
    _setsToday++;
    await sessions.clear();
    analytics.track('practice_set_complete', {
      'correct': session.correct,
      'independent': session.independent,
      'duration_s': session.duration.inSeconds,
    });
    if (!ref.mounted) return;
    state = FlowDone(
      PracticeResult(
        session: session,
        changes: changes,
        weakKp: weakKp,
        mistakesAdded: answers.where((a) => a.addedToMistakes).length,
        setsToday: _setsToday,
      ),
    );
    // 学情变了：首页的推荐要重新算
    ref.invalidate(recommendationsProvider);
  }

  /// 状态变化大的在前，其次是变化量大的。
  static int _byImportance(MasteryChange a, MasteryChange b) {
    if (a.statusChanged != b.statusChanged) return a.statusChanged ? -1 : 1;
    return b.delta.abs().compareTo(a.delta.abs());
  }

  /// 点 × 退出：已经做完的题保留，下次可以接着做。
  Future<void> exit() async {
    final s = state;
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    if (s is FlowActive) {
      analytics.track('practice_set_exit', {'at_index': s.index});
      if (s.session.answers.isEmpty) await sessions.clear();
    }
    if (!ref.mounted) return;
    state = const FlowIdle();
    ref.invalidate(recommendationsProvider);
    ref.invalidate(resumableSessionProvider);
  }

  /// 做完之后回到首页：清掉小结。
  void dismissResult() {
    if (state is FlowDone) state = const FlowIdle();
  }

  bool _isCurrent(FlowActive s) {
    final now = state;
    return ref.mounted && now is FlowActive && now.session.id == s.session.id;
  }

  Future<bool> _addMistake(
    MistakeRepository repository,
    Problem problem,
    CheckResult result,
    List<String> kps,
    DateTime now,
  ) async {
    final existing = await repository.getAll();
    if (existing.any((m) => m.isActive && m.problem.id == problem.id)) {
      return false;
    }
    await repository.save(
      MistakeEntry(
        id: newId(),
        problem: problem,
        source: MistakeSource.practice,
        knowledgePointIds: kps,
        finalAnswer: result.answerLabel,
        methodPoints: _solutionLines(result.solution),
        createdAt: now,
        review: const ReviewScheduler().initial(now),
      ),
    );
    ref.read(analyticsProvider).track('mistake_add', {'source': 'practice'});
    return true;
  }

  /// 解析按行拆开，最多取前几行作为"方法要点"（错题本里一条一条显示）。
  static List<String> _solutionLines(String? solution) {
    if (solution == null) return const [];
    return [
      for (final line in solution.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ].take(6).toList();
  }
}
