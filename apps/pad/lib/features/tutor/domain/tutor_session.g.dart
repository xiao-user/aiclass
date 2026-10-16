// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tutor_session.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_TutorTurn _$TutorTurnFromJson(Map<String, dynamic> json) => _TutorTurn(
  id: json['id'] as String,
  role: $enumDecode(_$TurnRoleEnumMap, json['role']),
  blocks:
      (json['blocks'] as List<dynamic>?)
          ?.map((e) => TutorBlock.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <TutorBlock>[],
  input: json['input'] == null
      ? null
      : StudentInput.fromJson(json['input'] as Map<String, dynamic>),
  displayText: json['displayText'] as String?,
  streaming: json['streaming'] as bool? ?? false,
  interrupted: json['interrupted'] as bool? ?? false,
);

Map<String, dynamic> _$TutorTurnToJson(_TutorTurn instance) =>
    <String, dynamic>{
      'id': instance.id,
      'role': _$TurnRoleEnumMap[instance.role]!,
      'blocks': instance.blocks.map((e) => e.toJson()).toList(),
      'input': ?instance.input?.toJson(),
      'displayText': ?instance.displayText,
      'streaming': instance.streaming,
      'interrupted': instance.interrupted,
    };

const _$TurnRoleEnumMap = {
  TurnRole.tutor: 'tutor',
  TurnRole.student: 'student',
};

_TutorSession _$TutorSessionFromJson(Map<String, dynamic> json) =>
    _TutorSession(
      id: json['id'] as String,
      problem: Problem.fromJson(json['problem'] as Map<String, dynamic>),
      turns:
          (json['turns'] as List<dynamic>?)
              ?.map((e) => TutorTurn.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <TutorTurn>[],
      phase:
          $enumDecodeNullable(_$TutorPhaseEnumMap, json['phase']) ??
          TutorPhase.understand,
      awaiting: json['awaiting'] == null
          ? const AwaitingInput()
          : AwaitingInput.fromJson(json['awaiting'] as Map<String, dynamic>),
      hint: json['hint'] == null
          ? const HintState()
          : HintState.fromJson(json['hint'] as Map<String, dynamic>),
      progress: json['progress'] == null
          ? null
          : TutorProgress.fromJson(json['progress'] as Map<String, dynamic>),
      outcome: json['outcome'] == null
          ? null
          : SessionOutcome.fromJson(json['outcome'] as Map<String, dynamic>),
      mistakeId: json['mistakeId'] as String?,
      fromPractice: json['fromPractice'] as bool? ?? false,
      startedAt: DateTime.parse(json['startedAt'] as String),
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
      completedAt: json['completedAt'] == null
          ? null
          : DateTime.parse(json['completedAt'] as String),
      abandoned: json['abandoned'] as bool? ?? false,
      context: json['context'] == null
          ? null
          : TutorContext.fromJson(json['context'] as Map<String, dynamic>),
      completionRecorded: json['completionRecorded'] as bool? ?? false,
    );

Map<String, dynamic> _$TutorSessionToJson(_TutorSession instance) =>
    <String, dynamic>{
      'id': instance.id,
      'problem': instance.problem.toJson(),
      'turns': instance.turns.map((e) => e.toJson()).toList(),
      'phase': _$TutorPhaseEnumMap[instance.phase]!,
      'awaiting': instance.awaiting.toJson(),
      'hint': instance.hint.toJson(),
      'progress': ?instance.progress?.toJson(),
      'outcome': ?instance.outcome?.toJson(),
      'mistakeId': ?instance.mistakeId,
      'fromPractice': instance.fromPractice,
      'startedAt': instance.startedAt.toIso8601String(),
      'updatedAt': ?instance.updatedAt?.toIso8601String(),
      'completedAt': ?instance.completedAt?.toIso8601String(),
      'abandoned': instance.abandoned,
      'context': ?instance.context?.toJson(),
      'completionRecorded': instance.completionRecorded,
    };

const _$TutorPhaseEnumMap = {
  TutorPhase.understand: 'understand',
  TutorPhase.strategy: 'strategy',
  TutorPhase.solve: 'solve',
  TutorPhase.answer: 'answer',
  TutorPhase.summary: 'summary',
  TutorPhase.variant: 'variant',
  TutorPhase.completed: 'completed',
};

_TutorInitialAttempt _$TutorInitialAttemptFromJson(Map<String, dynamic> json) =>
    _TutorInitialAttempt(
      kind: json['kind'] as String,
      value: json['value'] as String,
      reportedCorrect: json['reportedCorrect'] as bool?,
      hintsUsed: (json['hintsUsed'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$TutorInitialAttemptToJson(
  _TutorInitialAttempt instance,
) => <String, dynamic>{
  'kind': instance.kind,
  'value': instance.value,
  'reportedCorrect': ?instance.reportedCorrect,
  'hintsUsed': instance.hintsUsed,
};

_TutorContext _$TutorContextFromJson(
  Map<String, dynamic> json,
) => _TutorContext(
  grade: $enumDecode(_$GradeEnumMap, json['grade']),
  textbook: $enumDecode(_$TextbookEditionEnumMap, json['textbook']),
  hintStrictness: $enumDecode(_$HintStrictnessEnumMap, json['hintStrictness']),
  teachingPolicyVersion: (json['teachingPolicyVersion'] as num?)?.toInt() ?? 0,
  initialAttempt: json['initialAttempt'] == null
      ? null
      : TutorInitialAttempt.fromJson(
          json['initialAttempt'] as Map<String, dynamic>,
        ),
  practiceHintsUsed: (json['practiceHintsUsed'] as num?)?.toInt() ?? 0,
  weakKnowledgePointIds:
      (json['weakKnowledgePointIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  knowledgeStates:
      (json['knowledgeStates'] as List<dynamic>?)
          ?.map((e) => TutorKnowledgeState.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <TutorKnowledgeState>[],
  recentErrorCauses:
      (json['recentErrorCauses'] as List<dynamic>?)
          ?.map((e) => $enumDecode(_$ErrorCauseEnumMap, e))
          .toList() ??
      const <ErrorCause>[],
);

Map<String, dynamic> _$TutorContextToJson(
  _TutorContext instance,
) => <String, dynamic>{
  'grade': _$GradeEnumMap[instance.grade]!,
  'textbook': _$TextbookEditionEnumMap[instance.textbook]!,
  'hintStrictness': _$HintStrictnessEnumMap[instance.hintStrictness]!,
  'teachingPolicyVersion': instance.teachingPolicyVersion,
  'initialAttempt': ?instance.initialAttempt?.toJson(),
  'practiceHintsUsed': instance.practiceHintsUsed,
  'weakKnowledgePointIds': instance.weakKnowledgePointIds,
  'knowledgeStates': instance.knowledgeStates.map((e) => e.toJson()).toList(),
  'recentErrorCauses': instance.recentErrorCauses
      .map((e) => _$ErrorCauseEnumMap[e]!)
      .toList(),
};

const _$GradeEnumMap = {
  Grade.grade7: 'grade7',
  Grade.grade8: 'grade8',
  Grade.grade9: 'grade9',
};

const _$TextbookEditionEnumMap = {
  TextbookEdition.pep: 'pep',
  TextbookEdition.bnu: 'bnu',
  TextbookEdition.ecnu: 'ecnu',
  TextbookEdition.jsp: 'jsp',
  TextbookEdition.zjep: 'zjep',
  TextbookEdition.hkp: 'hkp',
  TextbookEdition.other: 'other',
};

const _$HintStrictnessEnumMap = {
  HintStrictness.lenient: 'lenient',
  HintStrictness.standard: 'standard',
  HintStrictness.strict: 'strict',
};

const _$ErrorCauseEnumMap = {
  ErrorCause.misread: 'misread',
  ErrorCause.concept: 'concept',
  ErrorCause.method: 'method',
  ErrorCause.calculation: 'calculation',
  ErrorCause.careless: 'careless',
};
