import 'dart:math' as math;

import '../../../shared/domain/enums.dart';
import 'kp_mastery.dart';
import 'mastery_model.dart';
import 'practice_record.dart';

class SkillObservation {
  const SkillObservation({
    required this.correct,
    required this.heavy,
    this.days = 0,
  });

  final bool correct;
  final bool heavy;
  final double days;

  Map<String, dynamic> toJson() => {
    'correct': correct,
    'heavy': heavy,
    'days': days,
  };

  @override
  bool operator ==(Object other) =>
      other is SkillObservation &&
      other.correct == correct &&
      other.heavy == heavy &&
      other.days == days;

  @override
  int get hashCode => Object.hash(correct, heavy, days);
}

class SkillState {
  const SkillState({required this.theta, this.n = 0, this.recent = const []});

  final double theta;
  final double n;
  final List<SkillObservation> recent;

  Map<String, dynamic> toJson(String id) => {
    'id': id,
    'theta': theta,
    'n': n,
    'recent': [for (final o in recent) o.toJson()],
  };
}

abstract final class EloModel {
  static const guessChoice = 0.25;
  static const studentA = 1.0;
  static const studentC = 0.05;
  static const thetaLimit = 6.0;

  static const fastMs = 3000;
  static const fastCorrectWeight = 0.5;

  static final masteryTheta = math.log(4);
  static const minObservations = 5;
  static const streak = 3;
  static const heavyCorrect = 2;
  static const recentLimit = 12;

  static const spinObservations = 10;
  static const spinWindowDays = 3.0;

  static const bandLow = 0.45;
  static const bandHigh = 0.9;
  static const target = 0.7;

  static double predict(double theta, double b, ProblemType type) {
    final g = type == ProblemType.choice ? guessChoice : 0.0;
    return g + (1 - g) * sigmoid(theta - b);
  }

  static double studentK(double n) => studentA / (1 + studentC * n);

  static (double, double)? observe(
    PracticeOutcome outcome, {
    bool fast = false,
  }) => switch (outcome) {
    PracticeOutcome.independent => (1.0, fast ? fastCorrectWeight : 1.0),
    PracticeOutcome.helped || PracticeOutcome.wrong => (0.0, 1.0),
    PracticeOutcome.tutored || PracticeOutcome.skipped => null,
  };

  static (double, double) updateStudent(
    double theta,
    double n,
    double y,
    double p, [
    double w = 1,
  ]) => (
    (theta + studentK(n) * w * (y - p)).clamp(-thetaLimit, thetaLimit),
    n + w,
  );

  static bool isHeavy(ProblemType type, int difficulty) =>
      type != ProblemType.choice || difficulty >= 2;

  static List<SkillObservation> _window(List<SkillObservation> recent) =>
      recent.length <= recentLimit
      ? recent
      : recent.sublist(recent.length - recentLimit);

  static bool mastered(double theta, List<SkillObservation> recent) {
    final window = _window(recent);
    return theta >= masteryTheta &&
        window.length >= minObservations &&
        window.skip(window.length - streak).every((o) => o.correct) &&
        window.where((o) => o.correct && o.heavy).length >= heavyCorrect;
  }

  static bool spinning(double theta, List<SkillObservation> recent) =>
      _window(recent).where((o) => o.days <= spinWindowDays).length >=
          spinObservations &&
      !mastered(theta, recent);

  static Map<String, SkillState> replay(
    Iterable<PracticeRecord> records, {
    required double Function(String skill) prior,
    required DateTime now,
  }) {
    final theta = <String, double>{};
    final n = <String, double>{};
    final recent = <String, List<SkillObservation>>{};
    for (final record in records) {
      if (record.skills.isEmpty ||
          !record.evidenceApplied ||
          record.evidenceKind != EvidenceKind.objective) {
        continue;
      }
      final seen = observe(record.outcome, fast: record.fast);
      if (seen == null) continue;
      final (y, w) = seen;
      final skills = record.skills.toSet().toList();
      for (final s in skills) {
        theta.putIfAbsent(s, () => prior(s));
        n.putIfAbsent(s, () => 0);
      }
      final mean =
          skills.fold<double>(0, (sum, s) => sum + theta[s]!) / skills.length;
      final b =
          record.itemB ?? MasteryModel.difficultyB[record.difficulty] ?? 0.0;
      final p = predict(mean, b, record.type);
      final days = now.difference(record.at).inSeconds / 86400;
      for (final s in skills) {
        final (t, count) = updateStudent(theta[s]!, n[s]!, y, p, w);
        theta[s] = t;
        n[s] = count;
        (recent[s] ??= []).add(
          SkillObservation(
            correct: y == 1.0,
            heavy: isHeavy(record.type, record.difficulty),
            days: days < 0 ? 0 : days,
          ),
        );
      }
    }
    return {
      for (final s in theta.keys)
        s: SkillState(theta: theta[s]!, n: n[s]!, recent: _window(recent[s]!)),
    };
  }
}
