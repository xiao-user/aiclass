import 'package:freezed_annotation/freezed_annotation.dart';

import '../../learning/learning.dart';
import 'practice_models.dart';

part 'practice_session.freezed.dart';
part 'practice_session.g.dart';

@freezed
abstract class SessionAnswer with _$SessionAnswer {
  const factory SessionAnswer({
    required String problemId,
    required PracticeOutcome outcome,
    @Default(<String>[]) List<String> kpIds,
    @Default(2) int difficulty,
    @Default(0) int durationMs,

    @Default(0) int hintLevel,

    String? answerLabel,

    @Default(false) bool addedToMistakes,
    @Default(false) bool viaTutor,
    @Default(false) bool remedialCompleted,
  }) = _SessionAnswer;

  factory SessionAnswer.fromJson(Map<String, dynamic> json) =>
      _$SessionAnswerFromJson(json);
}

@freezed
abstract class PracticeSession with _$PracticeSession {
  const PracticeSession._();

  const factory PracticeSession({
    required String id,
    required PracticeSetPlan plan,
    required DateTime startedAt,
    @Default(<SessionAnswer>[]) List<SessionAnswer> answers,

    @Default(<KpMastery>[]) List<KpMastery> before,
    DateTime? finishedAt,

    AdaptiveStopReason? stop,
  }) = _PracticeSession;

  factory PracticeSession.fromJson(Map<String, dynamic> json) =>
      _$PracticeSessionFromJson(json);

  int get size => plan.size;

  int get total => plan.adaptive ? plan.limit ?? size : size;

  bool get isComplete => plan.adaptive
      ? stop != null || answers.length >= total
      : answers.length >= size;

  int get correct => answers.where((a) => a.outcome.isRight).length;

  int get independent => answers
      .where((a) => !a.viaTutor && a.outcome == PracticeOutcome.independent)
      .length;

  int get wrong =>
      answers.where((a) => a.outcome == PracticeOutcome.wrong).length;

  Duration get duration =>
      Duration(milliseconds: answers.fold(0, (sum, a) => sum + a.durationMs));
}

class PracticeResult {
  const PracticeResult({
    required this.session,
    required this.changes,
    this.weakKp,
    this.mistakesAdded = 0,
    this.setsToday = 1,
  });

  final PracticeSession session;

  final List<MasteryChange> changes;

  final String? weakKp;

  final int mistakesAdded;

  final int setsToday;

  static const restAfterSets = 3;

  bool get shouldRest => setsToday >= restAfterSets;

  PracticeSetPlan get plan => session.plan;

  AdaptiveStopReason? get stop => session.stop;

  bool get perfect => session.size > 0 && session.independent == session.size;

  List<MasteryChange> get promoted => [
    for (final c in changes)
      if (c.statusChanged &&
          (c.statusAfter == KpStatus.solid ||
              c.statusAfter == KpStatus.mastered))
        c,
  ];
}

PracticeSource sourceOfKind(PracticeSetKind kind) => switch (kind) {
  PracticeSetKind.mixed => PracticeSource.recommend,
  PracticeSetKind.challenge => PracticeSource.challenge,
  PracticeSetKind.chapter => PracticeSource.chapter,
  PracticeSetKind.diagnostic => PracticeSource.diagnostic,
};

List<String> orderedKps(Iterable<String> kpIds, String focusKp) {
  final all = kpIds.toSet();
  if (!all.contains(focusKp)) return all.toList();
  return [focusKp, ...all.where((k) => k != focusKp)];
}
