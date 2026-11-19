import 'dart:math' as math;

import '../../../shared/domain/enums.dart';
import '../../review/review.dart';
import 'kp_mastery.dart';

enum PracticeOutcome {
  independent(1.0),

  helped(0.6),

  tutored(0.35),

  wrong(0.0),

  skipped(null);

  const PracticeOutcome(this.evidence);

  factory PracticeOutcome.fromTutor({
    required bool solved,
    required int maxHintLevel,
    required int wrongAttempts,
    bool independenceEligible = true,
  }) {
    if (!solved) return wrong;
    if (maxHintLevel >= 3) return tutored;
    if (maxHintLevel > 0 || wrongAttempts > 0 || !independenceEligible) {
      return helped;
    }
    return independent;
  }

  final double? evidence;

  bool get counts => evidence != null;

  bool get isRight => this == independent || this == helped;

  ReviewOutcome get reviewOutcome => switch (this) {
    independent => ReviewOutcome.independent,
    helped || tutored => ReviewOutcome.withHelp,
    wrong || skipped => ReviewOutcome.wrong,
  };
}

class MasteryModel {
  const MasteryModel({this.reviews = const ReviewScheduler()});

  final ReviewScheduler reviews;

  static const difficultyB = {1: -0.8, 2: 0.0, 3: 0.8};

  static const choiceGuess = 0.25;

  static const _maxTheta = 4.0;

  static const _forgetDays = 30.0;

  static const solidMastery = 0.8;
  static const solidEvidence = 4.0;

  static const weakMastery = 0.6;

  double prior({required Grade student, required Grade point}) {
    if (point.index < student.index) return 0.8;
    return point == student ? -0.4 : -1.6;
  }

  double successProbability({
    required double theta,
    required int difficulty,
    required ProblemType type,
  }) {
    final p = sigmoid(theta - (difficultyB[difficulty] ?? 0.0));
    final guess = type == ProblemType.choice ? choiceGuess : 0.0;
    return guess + (1 - guess) * p;
  }

  Map<String, double> weights(List<String> kpIds) {
    if (kpIds.isEmpty) return const {};
    if (kpIds.length == 1) return {kpIds.single: 1.0};
    final rest = 0.4 / (kpIds.length - 1);
    return {
      for (var i = 0; i < kpIds.length; i++) kpIds[i]: i == 0 ? 0.6 : rest,
    };
  }

  KpMastery apply(
    KpMastery? current, {
    required String kpId,
    required double prior,
    required PracticeOutcome outcome,
    required int difficulty,
    required ProblemType type,
    required DateTime now,
    double weight = 1.0,
    bool objective = true,
  }) {
    assert(outcome.counts, '不计入的作答（跳过）不应该更新学情');
    final evidence = !objective && outcome == PracticeOutcome.independent
        ? PracticeOutcome.helped.evidence!
        : outcome.evidence ?? 0.0;
    var base = current ?? KpMastery(kpId: kpId, theta: prior);
    base = _forget(base, prior, now);

    final expected = successProbability(
      theta: base.theta,
      difficulty: difficulty,
      type: type,
    );
    final step = (0.9 / math.sqrt(1 + base.n)).clamp(0.15, 0.9);
    final theta = (base.theta + step * weight * (evidence - expected)).clamp(
      -_maxTheta,
      _maxTheta,
    );
    final recent = objective ? [...base.recent, outcome.isRight] : base.recent;
    var next = base.copyWith(
      theta: theta,
      n: base.n + (objective ? weight : 0),
      lastAt: now,
      recent: recent.length > 5 ? recent.sublist(recent.length - 5) : recent,
    );
    if (objective || outcome == PracticeOutcome.wrong || next.review != null) {
      next = _schedule(
        next,
        !objective && outcome == PracticeOutcome.independent
            ? PracticeOutcome.helped
            : outcome,
        now,
      );
    }
    return next;
  }

  KpMastery _forget(KpMastery m, double prior, DateTime now) {
    final last = m.lastAt;
    if (last == null) return m;
    final days = now.difference(last).inMinutes / (60 * 24);
    if (days <= 0) return m;
    final tau = _forgetDays * (1 + (m.review?.level ?? 0));
    final kept = math.exp(-days / tau);
    return m.copyWith(theta: prior + (m.theta - prior) * kept);
  }

  KpMastery _schedule(KpMastery m, PracticeOutcome outcome, DateTime now) {
    var review = m.review;
    var masteredAt = m.masteredAt;

    if (review != null) {
      final due = !now.isBefore(review.dueAt);
      if (masteredAt != null) {
        if (outcome == PracticeOutcome.wrong) {
          masteredAt = null;
          review = reviews.initial(now);
        }
      } else if (due || outcome == PracticeOutcome.wrong) {
        final result = reviews.apply(review, outcome.reviewOutcome, now);
        review = result.state;
        if (result.mastered) masteredAt = now;
      }
    } else if (outcome.isRight &&
        m.n >= solidEvidence &&
        m.mastery >= solidMastery) {
      review = reviews.initial(now);
    }
    return m.copyWith(review: review, masteredAt: masteredAt);
  }
}
