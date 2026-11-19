import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../shared/domain/enums.dart';

part 'practice_models.freezed.dart';
part 'practice_models.g.dart';

enum PracticeSetKind { mixed, challenge, chapter, diagnostic }

enum PlanRole { focus, prerequisite, probe, review, challenge }

enum AdaptiveStopReason {
  mastered('mastered'),
  spinning('spinning'),
  tooHard('too_hard'),
  exhausted('exhausted'),
  size('size'),
  offline('offline');

  const AdaptiveStopReason(this.wire);

  final String wire;

  static AdaptiveStopReason fromWire(String? value) => values.firstWhere(
    (r) => r.wire == value,
    orElse: () => AdaptiveStopReason.size,
  );
}

enum ReasonCode {
  weak,
  prerequisite,
  probe,
  review,
  challenge,
  diagnostic,
  skill,

  confirm,

  diagnosis,
}

@freezed
abstract class PlanReason with _$PlanReason {
  const factory PlanReason({
    @JsonKey(unknownEnumValue: ReasonCode.weak) required ReasonCode code,

    String? kp,

    String? skill,

    int? mastery,

    String? otherKp,
    int? otherMastery,

    String? text,
  }) = _PlanReason;

  factory PlanReason.fromJson(Map<String, dynamic> json) =>
      _$PlanReasonFromJson(json);
}

@freezed
abstract class PlannedProblem with _$PlannedProblem {
  const factory PlannedProblem({
    required String id,
    @JsonKey(name: 'kp') required List<String> kpIds,

    required String focusKp,
    required int difficulty,
    required ProblemType type,
    @Default(false) bool figures,
    @JsonKey(unknownEnumValue: PlanRole.focus) required PlanRole role,

    required double predicted,

    @JsonKey(unknownEnumValue: ProblemOrigin.bank)
    @Default(ProblemOrigin.bank)
    ProblemOrigin origin,

    double? b,
    @Default(<String>[]) List<String> skills,
    String? selection,
  }) = _PlannedProblem;

  factory PlannedProblem.fromJson(Map<String, dynamic> json) =>
      _$PlannedProblemFromJson(json);
}

@freezed
abstract class PracticeSetPlan with _$PracticeSetPlan {
  const PracticeSetPlan._();

  const factory PracticeSetPlan({
    required String id,
    @JsonKey(unknownEnumValue: PracticeSetKind.mixed)
    required PracticeSetKind kind,
    required String focusKp,
    required double predictedSuccess,
    @Default(<PlanReason>[]) List<PlanReason> reasons,
    required List<PlannedProblem> problems,

    String? skill,
    @Default(0) int skillMatched,

    @Default(false) bool adaptive,
    int? limit,
  }) = _PracticeSetPlan;

  factory PracticeSetPlan.fromJson(Map<String, dynamic> json) =>
      _$PracticeSetPlanFromJson(json);

  int get size => problems.length;

  int get estimatedMinutes {
    final seconds = problems.fold<int>(
      0,
      (sum, p) =>
          sum +
          switch (p.type) {
            ProblemType.choice => 60,
            ProblemType.fill => 90,
            ProblemType.solve => 150,
          },
    );
    return (seconds / 60).ceil();
  }

  List<String> get kpIds => [
    ...{for (final p in problems) ...p.kpIds},
  ];
}

enum AnswerKind { choice, number, expression }

@freezed
abstract class PlayerAnswer with _$PlayerAnswer {
  const factory PlayerAnswer({
    required AnswerKind kind,
    required String value,
  }) = _PlayerAnswer;

  factory PlayerAnswer.fromJson(Map<String, dynamic> json) =>
      _$PlayerAnswerFromJson(json);
}

@freezed
abstract class CheckResult with _$CheckResult {
  const factory CheckResult({
    required bool correct,

    required String answerLabel,
    String? solution,
    @JsonKey(name: 'kp') @Default(<String>[]) List<String> kpIds,
    @Default(2) int difficulty,

    @Default(true) bool evidence,
    @JsonKey(unknownEnumValue: ProblemOrigin.bank)
    @Default(ProblemOrigin.bank)
    ProblemOrigin origin,
  }) = _CheckResult;

  factory CheckResult.fromJson(Map<String, dynamic> json) =>
      _$CheckResultFromJson(json);
}

enum ProblemReportReason {
  wrongAnswer('wrong_answer'),
  unclear('unclear'),
  display('display'),
  other('other');

  const ProblemReportReason(this.wire);

  final String wire;
}

@freezed
abstract class PracticeHint with _$PracticeHint {
  const factory PracticeHint({
    required int level,
    required String hint,

    @Default(true) bool ai,
  }) = _PracticeHint;

  factory PracticeHint.fromJson(Map<String, dynamic> json) =>
      _$PracticeHintFromJson(json);
}

@freezed
abstract class KpBankStat with _$KpBankStat {
  const factory KpBankStat({
    required String kp,
    @Default(0) int total,
    @Default(0) int choice,
    @Default(0) int fill,
    @Default(0) int solve,
    @Default(0) int d1,
    @Default(0) int d2,
    @Default(0) int d3,
    @Default(0) int figures,
  }) = _KpBankStat;

  factory KpBankStat.fromJson(Map<String, dynamic> json) =>
      _$KpBankStatFromJson(json);
}
