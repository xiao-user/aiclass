// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PlanReason _$PlanReasonFromJson(Map<String, dynamic> json) => _PlanReason(
  code: $enumDecode(
    _$ReasonCodeEnumMap,
    json['code'],
    unknownValue: ReasonCode.weak,
  ),
  kp: json['kp'] as String?,
  skill: json['skill'] as String?,
  mastery: (json['mastery'] as num?)?.toInt(),
  otherKp: json['otherKp'] as String?,
  otherMastery: (json['otherMastery'] as num?)?.toInt(),
  text: json['text'] as String?,
);

Map<String, dynamic> _$PlanReasonToJson(_PlanReason instance) =>
    <String, dynamic>{
      'code': _$ReasonCodeEnumMap[instance.code]!,
      'kp': ?instance.kp,
      'skill': ?instance.skill,
      'mastery': ?instance.mastery,
      'otherKp': ?instance.otherKp,
      'otherMastery': ?instance.otherMastery,
      'text': ?instance.text,
    };

const _$ReasonCodeEnumMap = {
  ReasonCode.weak: 'weak',
  ReasonCode.prerequisite: 'prerequisite',
  ReasonCode.probe: 'probe',
  ReasonCode.review: 'review',
  ReasonCode.challenge: 'challenge',
  ReasonCode.diagnostic: 'diagnostic',
  ReasonCode.skill: 'skill',
  ReasonCode.confirm: 'confirm',
  ReasonCode.diagnosis: 'diagnosis',
};

_PlannedProblem _$PlannedProblemFromJson(Map<String, dynamic> json) =>
    _PlannedProblem(
      id: json['id'] as String,
      kpIds: (json['kp'] as List<dynamic>).map((e) => e as String).toList(),
      focusKp: json['focusKp'] as String,
      difficulty: (json['difficulty'] as num).toInt(),
      type: $enumDecode(_$ProblemTypeEnumMap, json['type']),
      figures: json['figures'] as bool? ?? false,
      role: $enumDecode(
        _$PlanRoleEnumMap,
        json['role'],
        unknownValue: PlanRole.focus,
      ),
      predicted: (json['predicted'] as num).toDouble(),
      origin:
          $enumDecodeNullable(
            _$ProblemOriginEnumMap,
            json['origin'],
            unknownValue: ProblemOrigin.bank,
          ) ??
          ProblemOrigin.bank,
      b: (json['b'] as num?)?.toDouble(),
      skills:
          (json['skills'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      selection: json['selection'] as String?,
    );

Map<String, dynamic> _$PlannedProblemToJson(_PlannedProblem instance) =>
    <String, dynamic>{
      'id': instance.id,
      'kp': instance.kpIds,
      'focusKp': instance.focusKp,
      'difficulty': instance.difficulty,
      'type': _$ProblemTypeEnumMap[instance.type]!,
      'figures': instance.figures,
      'role': _$PlanRoleEnumMap[instance.role]!,
      'predicted': instance.predicted,
      'origin': _$ProblemOriginEnumMap[instance.origin]!,
      'b': ?instance.b,
      'skills': instance.skills,
      'selection': ?instance.selection,
    };

const _$ProblemTypeEnumMap = {
  ProblemType.choice: 'choice',
  ProblemType.fill: 'fill',
  ProblemType.solve: 'solve',
};

const _$PlanRoleEnumMap = {
  PlanRole.focus: 'focus',
  PlanRole.prerequisite: 'prerequisite',
  PlanRole.probe: 'probe',
  PlanRole.review: 'review',
  PlanRole.challenge: 'challenge',
};

const _$ProblemOriginEnumMap = {
  ProblemOrigin.bank: 'bank',
  ProblemOrigin.ai: 'ai',
};

_PracticeSetPlan _$PracticeSetPlanFromJson(Map<String, dynamic> json) =>
    _PracticeSetPlan(
      id: json['id'] as String,
      kind: $enumDecode(
        _$PracticeSetKindEnumMap,
        json['kind'],
        unknownValue: PracticeSetKind.mixed,
      ),
      focusKp: json['focusKp'] as String,
      predictedSuccess: (json['predictedSuccess'] as num).toDouble(),
      reasons:
          (json['reasons'] as List<dynamic>?)
              ?.map((e) => PlanReason.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <PlanReason>[],
      problems: (json['problems'] as List<dynamic>)
          .map((e) => PlannedProblem.fromJson(e as Map<String, dynamic>))
          .toList(),
      skill: json['skill'] as String?,
      skillMatched: (json['skillMatched'] as num?)?.toInt() ?? 0,
      adaptive: json['adaptive'] as bool? ?? false,
      limit: (json['limit'] as num?)?.toInt(),
    );

Map<String, dynamic> _$PracticeSetPlanToJson(_PracticeSetPlan instance) =>
    <String, dynamic>{
      'id': instance.id,
      'kind': _$PracticeSetKindEnumMap[instance.kind]!,
      'focusKp': instance.focusKp,
      'predictedSuccess': instance.predictedSuccess,
      'reasons': instance.reasons.map((e) => e.toJson()).toList(),
      'problems': instance.problems.map((e) => e.toJson()).toList(),
      'skill': ?instance.skill,
      'skillMatched': instance.skillMatched,
      'adaptive': instance.adaptive,
      'limit': ?instance.limit,
    };

const _$PracticeSetKindEnumMap = {
  PracticeSetKind.mixed: 'mixed',
  PracticeSetKind.challenge: 'challenge',
  PracticeSetKind.chapter: 'chapter',
  PracticeSetKind.diagnostic: 'diagnostic',
};

_PlayerAnswer _$PlayerAnswerFromJson(Map<String, dynamic> json) =>
    _PlayerAnswer(
      kind: $enumDecode(_$AnswerKindEnumMap, json['kind']),
      value: json['value'] as String,
    );

Map<String, dynamic> _$PlayerAnswerToJson(_PlayerAnswer instance) =>
    <String, dynamic>{
      'kind': _$AnswerKindEnumMap[instance.kind]!,
      'value': instance.value,
    };

const _$AnswerKindEnumMap = {
  AnswerKind.choice: 'choice',
  AnswerKind.number: 'number',
  AnswerKind.expression: 'expression',
};

_CheckResult _$CheckResultFromJson(Map<String, dynamic> json) => _CheckResult(
  correct: json['correct'] as bool,
  answerLabel: json['answerLabel'] as String,
  solution: json['solution'] as String?,
  kpIds:
      (json['kp'] as List<dynamic>?)?.map((e) => e as String).toList() ??
      const <String>[],
  difficulty: (json['difficulty'] as num?)?.toInt() ?? 2,
  evidence: json['evidence'] as bool? ?? true,
  origin:
      $enumDecodeNullable(
        _$ProblemOriginEnumMap,
        json['origin'],
        unknownValue: ProblemOrigin.bank,
      ) ??
      ProblemOrigin.bank,
);

Map<String, dynamic> _$CheckResultToJson(_CheckResult instance) =>
    <String, dynamic>{
      'correct': instance.correct,
      'answerLabel': instance.answerLabel,
      'solution': ?instance.solution,
      'kp': instance.kpIds,
      'difficulty': instance.difficulty,
      'evidence': instance.evidence,
      'origin': _$ProblemOriginEnumMap[instance.origin]!,
    };

_PracticeHint _$PracticeHintFromJson(Map<String, dynamic> json) =>
    _PracticeHint(
      level: (json['level'] as num).toInt(),
      hint: json['hint'] as String,
      ai: json['ai'] as bool? ?? true,
    );

Map<String, dynamic> _$PracticeHintToJson(_PracticeHint instance) =>
    <String, dynamic>{
      'level': instance.level,
      'hint': instance.hint,
      'ai': instance.ai,
    };

_KpBankStat _$KpBankStatFromJson(Map<String, dynamic> json) => _KpBankStat(
  kp: json['kp'] as String,
  total: (json['total'] as num?)?.toInt() ?? 0,
  choice: (json['choice'] as num?)?.toInt() ?? 0,
  fill: (json['fill'] as num?)?.toInt() ?? 0,
  solve: (json['solve'] as num?)?.toInt() ?? 0,
  d1: (json['d1'] as num?)?.toInt() ?? 0,
  d2: (json['d2'] as num?)?.toInt() ?? 0,
  d3: (json['d3'] as num?)?.toInt() ?? 0,
  figures: (json['figures'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$KpBankStatToJson(_KpBankStat instance) =>
    <String, dynamic>{
      'kp': instance.kp,
      'total': instance.total,
      'choice': instance.choice,
      'fill': instance.fill,
      'solve': instance.solve,
      'd1': instance.d1,
      'd2': instance.d2,
      'd3': instance.d3,
      'figures': instance.figures,
    };
