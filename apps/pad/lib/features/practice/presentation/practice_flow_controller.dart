import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../../review/review.dart';
import '../data/practice_providers.dart';
import '../domain/practice_hint_rules.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import '../domain/practice_session.dart';

enum QuestionPhase { answering, checking, feedback }

sealed class PracticeFlow {
  const PracticeFlow();
}

final class FlowIdle extends PracticeFlow {
  const FlowIdle();
}

final class FlowLoading extends PracticeFlow {
  const FlowLoading(this.plan);

  final PracticeSetPlan plan;
}

final class FlowFailed extends PracticeFlow {
  const FlowFailed(this.plan, this.error);

  final PracticeSetPlan plan;
  final AppException error;
}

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
    this.hints = const [],
    this.hintLoading = false,
    this.hintError,
    this.circleHelpReceived = false,
    this.explanationHelpReceived = false,
  });

  final PracticeSession session;

  final Map<String, Problem> bodies;
  final int index;
  final QuestionPhase phase;
  final DateTime shownAt;

  final PlayerAnswer? draft;

  final CheckResult? check;

  final AppException? error;

  final List<PracticeHint> hints;

  final bool hintLoading;

  final AppException? hintError;
  final bool circleHelpReceived;
  final bool explanationHelpReceived;

  int get hintLevel => explanationHelpReceived
      ? 4
      : hints.isEmpty && circleHelpReceived
      ? 1
      : hints.length;

  PlannedProblem get planned => session.plan.problems[index];

  Problem get problem => bodies[planned.id]!;

  int get total => session.total;

  bool get isLast => index + 1 >= total;

  bool get canSubmit =>
      phase == QuestionPhase.answering &&
      draft != null &&
      draft!.value.trim().isNotEmpty;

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
    List<PracticeHint>? hints,
    bool? hintLoading,
    AppException? Function()? hintError,
    bool? circleHelpReceived,
    bool? explanationHelpReceived,
  }) => FlowActive(
    session: session ?? this.session,
    bodies: bodies,
    index: index ?? this.index,
    phase: phase ?? this.phase,
    shownAt: shownAt ?? this.shownAt,
    draft: draft == null ? this.draft : draft(),
    check: check == null ? this.check : check(),
    error: error == null ? this.error : error(),
    hints: hints ?? this.hints,
    hintLoading: hintLoading ?? this.hintLoading,
    hintError: hintError == null ? this.hintError : hintError(),
    circleHelpReceived: circleHelpReceived ?? this.circleHelpReceived,
    explanationHelpReceived:
        explanationHelpReceived ?? this.explanationHelpReceived,
  );
}

final class FlowDone extends PracticeFlow {
  const FlowDone(this.result);

  final PracticeResult result;
}

final practiceFlowProvider =
    NotifierProvider<PracticeFlowController, PracticeFlow>(
      PracticeFlowController.new,
    );

class PracticeFlowController extends Notifier<PracticeFlow> {
  static const _maxDurationMs = 30 * 60 * 1000;

  bool _busy = false;

  Future<_Upcoming>? _upcoming;
  String? _upcomingKey;

  final _firstBySelection = <String, bool>{};
  static const _firstMemory = 64;

  @override
  PracticeFlow build() => const FlowIdle();

  Future<void> start(PracticeSetPlan plan) => _begin(plan);

  Future<void> resume(PracticeSession session) =>
      _begin(session.plan, resume: session);

  Future<void> retry() async {
    final s = state;
    if (s is FlowFailed) await _begin(s.plan);
  }

  Future<void> _begin(PracticeSetPlan plan, {PracticeSession? resume}) async {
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
      if (resume != null && plan.adaptive && answered >= plan.problems.length) {
        analytics.track('practice_resume', {
          'kind': plan.kind.name,
          'size': plan.size,
          'kp_count': plan.kpIds.length,
          'predicted_success': plan.predictedSuccess,
        });
        await _extend(resume, const {});
        return;
      }
      final remaining = plan.problems.skip(answered).toList();
      final bodies = await repository.problems([
        for (final p in remaining) p.id,
      ]);
      if (!ref.mounted) return;

      final byId = {for (final p in bodies) p.id: p};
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

  void select(PlayerAnswer? answer) {
    final s = state;
    if (s is! FlowActive || s.phase != QuestionPhase.answering) return;
    state = s.copyWith(draft: () => answer, error: () => null);
  }

  void recordCircleHelp({required String sessionId, required int index}) {
    if (!ref.mounted) return;
    final s = state;
    if (s is! FlowActive ||
        s.session.id != sessionId ||
        s.index != index ||
        s.phase != QuestionPhase.answering ||
        s.circleHelpReceived) {
      return;
    }
    state = s.copyWith(circleHelpReceived: true);
  }

  void recordExplanationHelp({required String sessionId, required int index}) {
    if (!ref.mounted) return;
    final s = state;
    if (s is! FlowActive ||
        s.session.id != sessionId ||
        s.index != index ||
        s.phase != QuestionPhase.answering ||
        s.explanationHelpReceived) {
      return;
    }
    state = s.copyWith(explanationHelpReceived: true);
  }

  Future<void> requestHint() async {
    final s = state;
    if (s is! FlowActive || s.phase != QuestionPhase.answering) return;
    if (s.hintLoading) return;
    final strictness = ref.read(parentSettingsProvider).hintStrictness;
    final level = s.hints.length + 1;
    if (level > PracticeHintRules.maxLevel(strictness)) return;
    final repository = ref.read(practiceRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final problemId = s.planned.id;

    state = s.copyWith(hintLoading: true, hintError: () => null);
    try {
      final hint = await repository.hint(problemId, level);
      final now = state;
      if (!_isCurrent(s) ||
          now is! FlowActive ||
          now.planned.id != problemId ||
          now.phase != QuestionPhase.answering) {
        if (_isCurrent(s) && now is FlowActive && now.hintLoading) {
          state = now.copyWith(hintLoading: false);
        }
        return;
      }
      state = now.copyWith(hints: [...now.hints, hint], hintLoading: false);
      analytics.track('practice_help', {'action': 'hint', 'level': level});
    } catch (error) {
      final now = state;
      if (_isCurrent(s) && now is FlowActive && now.planned.id == problemId) {
        state = now.copyWith(
          hintLoading: false,
          hintError: () => AppException.from(error),
        );
      }
    }
  }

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
    final selection = planned.selection;
    final answerMs = clock
        .now()
        .difference(s.shownAt)
        .inMilliseconds
        .clamp(0, _maxDurationMs);
    final fast = selection != null && answerMs < EloModel.fastMs;

    state = s.copyWith(phase: QuestionPhase.checking, error: () => null);
    try {
      final CheckResult result;
      try {
        result = await repository.check(
          planned.id,
          draft,
          predicted: planned.predicted,
          context: selection == null
              ? null
              : CheckContext(
                  selection: selection,
                  hinted: s.hintLevel > 0,
                  fast: fast,
                  first: _firstBySelection[selection],
                  durationMs: answerMs,
                ),
        );
        if (selection != null) _firstBySelection.remove(selection);
      } catch (error) {
        if (_isCurrent(s)) {
          state = s.copyWith(
            phase: QuestionPhase.answering,
            error: () => AppException.from(error),
          );
        }
        return;
      }

      final now = clock.now();
      final hintLevel = s.hintLevel;
      final outcome = PracticeOutcome.fromTutor(
        solved: result.correct,
        maxHintLevel: hintLevel,
        wrongAttempts: 0,
      );
      final kps = orderedKps(
        result.kpIds.isEmpty ? planned.kpIds : result.kpIds,
        planned.focusKp,
      );
      final durationMs = now
          .difference(s.shownAt)
          .inMilliseconds
          .clamp(0, _maxDurationMs);

      final addedMistake =
          !result.correct &&
          result.evidence &&
          await _addMistake(mistakes, problem, result, kps, now);

      final answer = SessionAnswer(
        problemId: planned.id,
        outcome: outcome,
        kpIds: kps,
        difficulty: result.difficulty,
        durationMs: durationMs,
        hintLevel: hintLevel,
        answerLabel: result.answerLabel,
        addedToMistakes: addedMistake,
      );
      final session = s.session.copyWith(
        answers: [...s.session.answers, answer],
      );
      await sessions.save(session);
      final service = await servicePromise;
      await service.record(
        PracticeRecord(
          id: 'practice:${session.id}:${s.index}',
          problemId: planned.id,
          kpIds: kps,
          outcome: outcome,
          difficulty: result.difficulty,
          type: planned.type,
          source: sourceOfKind(session.plan.kind),
          at: now,
          setId: session.id,
          durationMs: durationMs,
          hintLevel: hintLevel,
          evidenceKind: result.evidence
              ? EvidenceKind.objective
              : EvidenceKind.activityOnly,
          skills: planned.skills,
          itemB: planned.b,
          selectionId: selection,
          fast: fast,
        ),
      );
      analytics.track('practice_answer', {
        'correct': result.correct,
        'source': session.plan.kind.name,
        'difficulty': result.difficulty,
        'duration_s': durationMs ~/ 1000,
        'hint_level': hintLevel,
        'origin': planned.origin.name,
      });
      if (_isCurrent(s)) {
        state = s.copyWith(
          session: session,
          phase: QuestionPhase.feedback,
          check: () => result,
          error: () => null,
        );
        if (session.plan.adaptive && !session.isComplete) {
          _prefetchAfterCheck(session);
        }
      }
    } finally {
      _busy = false;
    }
  }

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
          id: 'practice:${session.id}:${s.index}',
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

  Future<void> tutorReturned({
    required bool completed,
    bool solved = false,
    bool evidenceEligible = true,
    bool independenceEligible = false,
    int maxHintLevel = 0,
    int wrongAttempts = 0,
    String? problemId,
  }) async {
    final s = state;
    if (s is! FlowActive || s.phase == QuestionPhase.checking || _busy) return;
    if (problemId != null && s.planned.id != problemId) return;
    if (s.phase == QuestionPhase.feedback) {
      if (!completed) return;
      _busy = true;
      final sessions = ref.read(practiceSessionRepositoryProvider);
      try {
        final updated = s.session.copyWith(
          answers: [
            for (final answer in s.session.answers)
              answer.problemId == s.planned.id
                  ? answer.copyWith(remedialCompleted: true)
                  : answer,
          ],
        );
        await sessions.save(updated);
        if (_isCurrent(s)) state = s.copyWith(session: updated);
      } finally {
        _busy = false;
      }
      return;
    }
    _busy = true;
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final clock = ref.read(clockProvider);
    final learning = ref.read(learningServiceProvider.future);
    try {
      final now = clock.now();
      final planned = s.planned;
      final outcome = completed && evidenceEligible
          ? PracticeOutcome.fromTutor(
              solved: solved,
              maxHintLevel: maxHintLevel,
              wrongAttempts: wrongAttempts,
              independenceEligible: independenceEligible,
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
        hintLevel: maxHintLevel,
        viaTutor: true,
      );
      final session = s.session.copyWith(
        answers: [...s.session.answers, answer],
      );
      await sessions.save(session);
      final service = await learning;
      await service.record(
        PracticeRecord(
          id: 'practice:${session.id}:${s.index}',
          problemId: planned.id,
          kpIds: planned.kpIds,
          outcome: outcome,
          difficulty: planned.difficulty,
          type: planned.type,
          source: sourceOfKind(session.plan.kind),
          setId: session.id,
          at: now,
          durationMs: durationMs,
          hintLevel: maxHintLevel,
          viaTutor: true,
          evidenceKind: EvidenceKind.activityOnly,
        ),
      );
      if (_isCurrent(s)) await _advance(s.copyWith(session: session));
    } finally {
      _busy = false;
    }
  }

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
    final session = s.session;
    if (session.isComplete) {
      return _finish(
        session,
        stop: session.plan.adaptive
            ? session.stop ?? AdaptiveStopReason.size
            : null,
      );
    }
    if (session.answers.length >= session.plan.problems.length) {
      return _extend(session, s.bodies);
    }
    if (!ref.mounted) return;
    state = FlowActive(
      session: session,
      bodies: s.bodies,
      index: session.answers.length,
      phase: QuestionPhase.answering,
      shownAt: ref.read(clockProvider).now(),
    );
  }

  Future<AdaptiveStep> nextAdaptive({
    required String kp,
    required String skill,
    List<String> done = const [],
    int size = AdaptiveQuery.defaultSize,
  }) async {
    final repository = ref.read(practiceRepositoryProvider);
    final service = await ref.read(learningServiceProvider.future);
    final skills = await service.skillStates();
    final seen = await service.seenProblemIds(limit: AdaptiveQuery.maxSeen);
    final step = await repository.nextProblem(
      AdaptiveQuery(
        grade: service.grade,
        kp: kp,
        skill: skill,
        skills: skills,
        seen: seen,
        done: done,
        size: size,
      ),
    );
    final selection = step is AdaptiveItem ? step.problem.selection : null;
    if (selection != null) {
      _firstBySelection[selection] = (skills[skill]?.n ?? 0) == 0;
      if (_firstBySelection.length > _firstMemory) {
        _firstBySelection.remove(_firstBySelection.keys.first);
      }
    }
    return step;
  }

  String _upcomingKeyOf(PracticeSession session) =>
      '${session.id}:${session.answers.length}';

  void _prepareNext(PracticeSession session) {
    final skill = session.plan.skill;
    if (!session.plan.adaptive || skill == null || session.isComplete) return;
    final key = _upcomingKeyOf(session);
    if (_upcomingKey == key && _upcoming != null) return;
    _upcomingKey = key;
    _upcoming = _fetchUpcoming(session, skill);
  }

  Future<_Upcoming> _upcomingFor(PracticeSession session) {
    _prepareNext(session);
    final upcoming = _upcoming;
    if (upcoming == null || _upcomingKey != _upcomingKeyOf(session)) {
      return Future.value(const _UpcomingStop(AdaptiveStopReason.size));
    }
    return upcoming;
  }

  void _prefetchAfterCheck(PracticeSession session) {
    final upcoming = _upcomingFor(session);
    unawaited(
      upcoming.then((next) {
        if (next is! _UpcomingStop ||
            next.reason == AdaptiveStopReason.offline ||
            !ref.mounted) {
          return;
        }
        final now = state;
        if (now is! FlowActive ||
            now.session.id != session.id ||
            now.session.answers.length != session.answers.length ||
            now.phase != QuestionPhase.feedback) {
          return;
        }
        state = now.copyWith(session: now.session.copyWith(stop: next.reason));
      }),
    );
  }

  Future<_Upcoming> _fetchUpcoming(
    PracticeSession session,
    String skill,
  ) async {
    try {
      final repository = ref.read(practiceRepositoryProvider);
      final step = await nextAdaptive(
        kp: session.plan.focusKp,
        skill: skill,
        done: [for (final p in session.plan.problems) p.id],
        size: session.total,
      );
      switch (step) {
        case AdaptiveItem(:final problem):
          final bodies = await repository.problems([problem.id]);
          final body = bodies.where((b) => b.id == problem.id).firstOrNull;
          return body == null
              ? const _UpcomingStop(AdaptiveStopReason.offline)
              : _UpcomingItem(problem, body);
        case AdaptiveStopped(:final reason):
          return _UpcomingStop(reason);
        case AdaptiveUnsupported():
          return const _UpcomingStop(AdaptiveStopReason.exhausted);
      }
    } on Object {
      return const _UpcomingStop(AdaptiveStopReason.offline);
    }
  }

  Future<void> _extend(
    PracticeSession session,
    Map<String, Problem> bodies,
  ) async {
    if (session.isComplete) {
      return _finish(session, stop: session.stop ?? AdaptiveStopReason.size);
    }
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final clock = ref.read(clockProvider);
    var next = await _upcomingFor(session);
    if (next case _UpcomingStop(reason: AdaptiveStopReason.offline)) {
      _upcomingKey = null;
      next = await _upcomingFor(session);
    }
    if (!_stillOn(session)) return;
    switch (next) {
      case _UpcomingStop(:final reason):
        await _finish(session, stop: reason);
      case _UpcomingItem(:final problem, :final body):
        final plan = session.plan;
        final extended = session.copyWith(
          plan: plan.copyWith(
            problems: [...plan.problems, problem],
            skillMatched: plan.skillMatched + 1,
          ),
        );
        await sessions.save(extended);
        if (!_stillOn(session)) return;
        state = FlowActive(
          session: extended,
          bodies: {...bodies, problem.id: body},
          index: extended.answers.length,
          phase: QuestionPhase.answering,
          shownAt: clock.now(),
        );
    }
  }

  bool _stillOn(PracticeSession session) {
    if (!ref.mounted) return false;
    return switch (state) {
      FlowActive(session: final current) => current.id == session.id,
      FlowLoading(:final plan) => plan.id == session.plan.id,
      _ => false,
    };
  }

  Future<void> _finish(
    PracticeSession current, {
    AdaptiveStopReason? stop,
  }) async {
    final sessions = ref.read(practiceSessionRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final repository = ref.read(practiceRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final dailyCounts = ref.read(practiceDailyCountsProvider.notifier);
    final now = ref.read(clockProvider).now();

    final service = await servicePromise;
    final after = await service.snapshot();
    final before = LearningSnapshot(
      mastery: {for (final m in current.before) m.kpId: m},
      graph: service.graph,
      grade: service.grade,
      now: current.startedAt,
      model: service.model,
    );
    final answers = current.answers;
    final changes = after.changesSince(before, [
      for (final a in answers)
        if (a.outcome.counts) ...a.kpIds,
    ])..sort(_byImportance);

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
    unawaited(_generateAfterMistakes(repository, service, after, missed));

    final session = current.copyWith(
      finishedAt: now,
      stop: stop ?? current.stop,
    );
    final setsToday = (await dailyCounts.countSet()).sets;
    await sessions.clear();
    analytics.track('practice_set_complete', {
      'correct': session.correct,
      'independent': session.independent,
      'duration_s': session.duration.inSeconds,
      'stop': ?session.stop?.wire,
    });
    if (!ref.mounted) return;
    state = FlowDone(
      PracticeResult(
        session: session,
        changes: changes,
        weakKp: weakKp,
        mistakesAdded: answers.where((a) => a.addedToMistakes).length,
        setsToday: setsToday,
      ),
    );
    ref.invalidate(recommendationsProvider);
  }

  static Future<void> _generateAfterMistakes(
    PracticeRepository repository,
    LearningService service,
    LearningSnapshot snapshot,
    Set<String> missed,
  ) async {
    final chapters = [
      for (final kp in missed)
        if (service.graph.subjectOf(kp) != Subject.math) kp,
    ];
    if (chapters.isEmpty) return;
    try {
      final seen = await service.seenProblemIds();
      for (final kp in chapters.take(2)) {
        final subject = service.graph.subjectOf(kp);
        await repository.generate(
          GenerateQuery.from(
            snapshot,
            subject: subject,
            kp: kp,
            seen: seen,
            wrong: await service.wrongProblemIds(subject: subject),
          ),
        );
      }
    } on Object {
      // The next set can be requested when the learner needs it.
    }
  }

  static int _byImportance(MasteryChange a, MasteryChange b) {
    if (a.statusChanged != b.statusChanged) return a.statusChanged ? -1 : 1;
    return b.delta.abs().compareTo(a.delta.abs());
  }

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

  static List<String> _solutionLines(String? solution) {
    if (solution == null) return const [];
    return [
      for (final line in solution.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ].take(6).toList();
  }
}

sealed class _Upcoming {
  const _Upcoming();
}

final class _UpcomingItem extends _Upcoming {
  const _UpcomingItem(this.problem, this.body);

  final PlannedProblem problem;
  final Problem body;
}

final class _UpcomingStop extends _Upcoming {
  const _UpcomingStop(this.reason);

  final AdaptiveStopReason reason;
}
