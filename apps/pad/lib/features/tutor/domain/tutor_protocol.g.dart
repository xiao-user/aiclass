// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'tutor_protocol.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AwaitingInput _$AwaitingInputFromJson(Map<String, dynamic> json) =>
    _AwaitingInput(
      kind:
          $enumDecodeNullable(_$AwaitingKindEnumMap, json['kind']) ??
          AwaitingKind.none,
      choices:
          (json['choices'] as List<dynamic>?)
              ?.map((e) => InputChoice.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <InputChoice>[],
      placeholder: json['placeholder'] as String?,
      unit: json['unit'] as String?,
    );

Map<String, dynamic> _$AwaitingInputToJson(_AwaitingInput instance) =>
    <String, dynamic>{
      'kind': _$AwaitingKindEnumMap[instance.kind]!,
      'choices': instance.choices.map((e) => e.toJson()).toList(),
      'placeholder': ?instance.placeholder,
      'unit': ?instance.unit,
    };

const _$AwaitingKindEnumMap = {
  AwaitingKind.none: 'none',
  AwaitingKind.text: 'text',
  AwaitingKind.number: 'number',
  AwaitingKind.choice: 'choice',
};

_InputChoice _$InputChoiceFromJson(Map<String, dynamic> json) =>
    _InputChoice(key: json['key'] as String, text: json['text'] as String);

Map<String, dynamic> _$InputChoiceToJson(_InputChoice instance) =>
    <String, dynamic>{'key': instance.key, 'text': instance.text};

_HintState _$HintStateFromJson(Map<String, dynamic> json) => _HintState(
  usedLevel: (json['usedLevel'] as num?)?.toInt() ?? 0,
  nextLevel: (json['nextLevel'] as num?)?.toInt() ?? 1,
  available: json['available'] as bool? ?? true,
  lockedReason: $enumDecodeNullable(
    _$HintLockReasonEnumMap,
    json['lockedReason'],
  ),
  attemptsNeeded: (json['attemptsNeeded'] as num?)?.toInt(),
  unlockAfterSeconds: (json['unlockAfterSeconds'] as num?)?.toInt(),
);

Map<String, dynamic> _$HintStateToJson(_HintState instance) =>
    <String, dynamic>{
      'usedLevel': instance.usedLevel,
      'nextLevel': instance.nextLevel,
      'available': instance.available,
      'lockedReason': ?_$HintLockReasonEnumMap[instance.lockedReason],
      'attemptsNeeded': ?instance.attemptsNeeded,
      'unlockAfterSeconds': ?instance.unlockAfterSeconds,
    };

const _$HintLockReasonEnumMap = {
  HintLockReason.tryFirst: 'try_first',
  HintLockReason.needAttempts: 'need_attempts',
  HintLockReason.maxReached: 'max_reached',
};

_TutorProgress _$TutorProgressFromJson(Map<String, dynamic> json) =>
    _TutorProgress(
      done: (json['done'] as num).toInt(),
      total: (json['total'] as num).toInt(),
    );

Map<String, dynamic> _$TutorProgressToJson(_TutorProgress instance) =>
    <String, dynamic>{'done': instance.done, 'total': instance.total};

_SessionOutcome _$SessionOutcomeFromJson(Map<String, dynamic> json) =>
    _SessionOutcome(
      solved: json['solved'] as bool,
      hintsUsed: (json['hintsUsed'] as num).toInt(),
      maxHintLevel: (json['maxHintLevel'] as num).toInt(),
      wrongAttempts: (json['wrongAttempts'] as num).toInt(),
      variantCorrect: json['variantCorrect'] as bool?,
      finalAnswer: json['finalAnswer'] as String?,
      methodPoints:
          (json['methodPoints'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      knowledgePointIds:
          (json['knowledgePointIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      suggestedErrorCause: $enumDecodeNullable(
        _$ErrorCauseEnumMap,
        json['suggestedErrorCause'],
      ),
      diagnosis: json['diagnosis'] as String?,
      focusSkill: json['focusSkill'] as String?,
      recap: json['recap'] as String?,
      evidenceEligible: json['evidenceEligible'] as bool? ?? true,
      independenceEligible: json['independenceEligible'] as bool? ?? false,
      answerStatus: json['answerStatus'] as String? ?? 'unverified',
      answerSource: json['answerSource'] as String? ?? 'legacy_or_missing',
      variantOutcome: json['variantOutcome'] == null
          ? null
          : VariantOutcome.fromJson(
              json['variantOutcome'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$SessionOutcomeToJson(_SessionOutcome instance) =>
    <String, dynamic>{
      'solved': instance.solved,
      'hintsUsed': instance.hintsUsed,
      'maxHintLevel': instance.maxHintLevel,
      'wrongAttempts': instance.wrongAttempts,
      'variantCorrect': ?instance.variantCorrect,
      'finalAnswer': ?instance.finalAnswer,
      'methodPoints': instance.methodPoints,
      'knowledgePointIds': instance.knowledgePointIds,
      'suggestedErrorCause': ?_$ErrorCauseEnumMap[instance.suggestedErrorCause],
      'diagnosis': ?instance.diagnosis,
      'focusSkill': ?instance.focusSkill,
      'recap': ?instance.recap,
      'evidenceEligible': instance.evidenceEligible,
      'independenceEligible': instance.independenceEligible,
      'answerStatus': instance.answerStatus,
      'answerSource': instance.answerSource,
      'variantOutcome': ?instance.variantOutcome?.toJson(),
    };

const _$ErrorCauseEnumMap = {
  ErrorCause.misread: 'misread',
  ErrorCause.concept: 'concept',
  ErrorCause.method: 'method',
  ErrorCause.calculation: 'calculation',
  ErrorCause.careless: 'careless',
};

_VariantOutcome _$VariantOutcomeFromJson(Map<String, dynamic> json) =>
    _VariantOutcome(
      problem: Problem.fromJson(json['problem'] as Map<String, dynamic>),
      correct: json['correct'] as bool?,
      hintsUsed: (json['hintsUsed'] as num?)?.toInt() ?? 0,
      maxHintLevel: (json['maxHintLevel'] as num?)?.toInt() ?? 0,
      wrongAttempts: (json['wrongAttempts'] as num?)?.toInt() ?? 0,
      finalAnswer: json['finalAnswer'] as String?,
      methodPoints:
          (json['methodPoints'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      evidenceEligible: json['evidenceEligible'] as bool? ?? true,
      independenceEligible: json['independenceEligible'] as bool? ?? false,
      answerStatus: json['answerStatus'] as String? ?? 'unverified',
    );

Map<String, dynamic> _$VariantOutcomeToJson(_VariantOutcome instance) =>
    <String, dynamic>{
      'problem': instance.problem.toJson(),
      'correct': ?instance.correct,
      'hintsUsed': instance.hintsUsed,
      'maxHintLevel': instance.maxHintLevel,
      'wrongAttempts': instance.wrongAttempts,
      'finalAnswer': ?instance.finalAnswer,
      'methodPoints': instance.methodPoints,
      'evidenceEligible': instance.evidenceEligible,
      'independenceEligible': instance.independenceEligible,
      'answerStatus': instance.answerStatus,
    };

_TutorKnowledgeState _$TutorKnowledgeStateFromJson(Map<String, dynamic> json) =>
    _TutorKnowledgeState(
      knowledgePointId: json['knowledgePointId'] as String,
      mastery: (json['mastery'] as num).toDouble(),
      evidenceCount: (json['evidenceCount'] as num).toDouble(),
    );

Map<String, dynamic> _$TutorKnowledgeStateToJson(
  _TutorKnowledgeState instance,
) => <String, dynamic>{
  'knowledgePointId': instance.knowledgePointId,
  'mastery': instance.mastery,
  'evidenceCount': instance.evidenceCount,
};

_TutorConversationMessage _$TutorConversationMessageFromJson(
  Map<String, dynamic> json,
) => _TutorConversationMessage(
  role: json['role'] as String,
  content: json['content'] as String,
);

Map<String, dynamic> _$TutorConversationMessageToJson(
  _TutorConversationMessage instance,
) => <String, dynamic>{'role': instance.role, 'content': instance.content};

TextInput _$TextInputFromJson(Map<String, dynamic> json) =>
    TextInput(text: json['text'] as String, $type: json['type'] as String?);

Map<String, dynamic> _$TextInputToJson(TextInput instance) => <String, dynamic>{
  'text': instance.text,
  'type': instance.$type,
};

NumberInput _$NumberInputFromJson(Map<String, dynamic> json) =>
    NumberInput(value: json['value'] as String, $type: json['type'] as String?);

Map<String, dynamic> _$NumberInputToJson(NumberInput instance) =>
    <String, dynamic>{'value': instance.value, 'type': instance.$type};

ChoiceInput _$ChoiceInputFromJson(Map<String, dynamic> json) =>
    ChoiceInput(key: json['key'] as String, $type: json['type'] as String?);

Map<String, dynamic> _$ChoiceInputToJson(ChoiceInput instance) =>
    <String, dynamic>{'key': instance.key, 'type': instance.$type};

HintRequestInput _$HintRequestInputFromJson(Map<String, dynamic> json) =>
    HintRequestInput(
      level: (json['level'] as num).toInt(),
      $type: json['type'] as String?,
    );

Map<String, dynamic> _$HintRequestInputToJson(HintRequestInput instance) =>
    <String, dynamic>{'level': instance.level, 'type': instance.$type};

CommandInput _$CommandInputFromJson(Map<String, dynamic> json) => CommandInput(
  command: $enumDecode(_$TutorCommandEnumMap, json['command']),
  focusText: json['focusText'] as String?,
  $type: json['type'] as String?,
);

Map<String, dynamic> _$CommandInputToJson(CommandInput instance) =>
    <String, dynamic>{
      'command': _$TutorCommandEnumMap[instance.command]!,
      'focusText': ?instance.focusText,
      'type': instance.$type,
    };

const _$TutorCommandEnumMap = {
  TutorCommand.dontUnderstand: 'dont_understand',
  TutorCommand.rephrase: 'rephrase',
  TutorCommand.iSolvedIt: 'i_solved_it',
  TutorCommand.skipVariant: 'skip_variant',
  TutorCommand.showExplanation: 'show_explanation',
};

_TutorActivity _$TutorActivityFromJson(Map<String, dynamic> json) =>
    _TutorActivity(
      id: json['id'] as String,
      skill: json['skill'] as String,
      operation: json['operation'] as String,
      state: json['state'] as String,
      tool: json['tool'] as String?,
      summary: json['summary'] as String?,
    );

Map<String, dynamic> _$TutorActivityToJson(_TutorActivity instance) =>
    <String, dynamic>{
      'id': instance.id,
      'skill': instance.skill,
      'operation': instance.operation,
      'state': instance.state,
      'tool': ?instance.tool,
      'summary': ?instance.summary,
    };

TurnStarted _$TurnStartedFromJson(Map<String, dynamic> json) => TurnStarted(
  turnId: json['turnId'] as String,
  phase: $enumDecodeNullable(_$TutorPhaseEnumMap, json['phase']),
  status: json['status'] as String?,
  $type: json['event'] as String?,
);

Map<String, dynamic> _$TurnStartedToJson(TurnStarted instance) =>
    <String, dynamic>{
      'turnId': instance.turnId,
      'phase': ?_$TutorPhaseEnumMap[instance.phase],
      'status': ?instance.status,
      'event': instance.$type,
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

StatusEvent _$StatusEventFromJson(Map<String, dynamic> json) => StatusEvent(
  turnId: json['turnId'] as String,
  text: json['text'] as String,
  activity: json['activity'] == null
      ? null
      : TutorActivity.fromJson(json['activity'] as Map<String, dynamic>),
  $type: json['event'] as String?,
);

Map<String, dynamic> _$StatusEventToJson(StatusEvent instance) =>
    <String, dynamic>{
      'turnId': instance.turnId,
      'text': instance.text,
      'activity': ?instance.activity?.toJson(),
      'event': instance.$type,
    };

BlockStarted _$BlockStartedFromJson(Map<String, dynamic> json) => BlockStarted(
  turnId: json['turnId'] as String,
  blockId: json['blockId'] as String,
  blockType: json['blockType'] as String,
  level: (json['level'] as num?)?.toInt(),
  tone: $enumDecodeNullable(_$FeedbackToneEnumMap, json['tone']),
  $type: json['event'] as String?,
);

Map<String, dynamic> _$BlockStartedToJson(BlockStarted instance) =>
    <String, dynamic>{
      'turnId': instance.turnId,
      'blockId': instance.blockId,
      'blockType': instance.blockType,
      'level': ?instance.level,
      'tone': ?_$FeedbackToneEnumMap[instance.tone],
      'event': instance.$type,
    };

const _$FeedbackToneEnumMap = {
  FeedbackTone.positive: 'positive',
  FeedbackTone.neutral: 'neutral',
  FeedbackTone.corrective: 'corrective',
};

BlockDelta _$BlockDeltaFromJson(Map<String, dynamic> json) => BlockDelta(
  turnId: json['turnId'] as String,
  blockId: json['blockId'] as String,
  delta: json['delta'] as String,
  $type: json['event'] as String?,
);

Map<String, dynamic> _$BlockDeltaToJson(BlockDelta instance) =>
    <String, dynamic>{
      'turnId': instance.turnId,
      'blockId': instance.blockId,
      'delta': instance.delta,
      'event': instance.$type,
    };

BlockCompleted _$BlockCompletedFromJson(Map<String, dynamic> json) =>
    BlockCompleted(
      turnId: json['turnId'] as String,
      block: TutorBlock.fromJson(json['block'] as Map<String, dynamic>),
      $type: json['event'] as String?,
    );

Map<String, dynamic> _$BlockCompletedToJson(BlockCompleted instance) =>
    <String, dynamic>{
      'turnId': instance.turnId,
      'block': instance.block.toJson(),
      'event': instance.$type,
    };

TurnCompleted _$TurnCompletedFromJson(Map<String, dynamic> json) =>
    TurnCompleted(
      turnId: json['turnId'] as String,
      phase: $enumDecode(_$TutorPhaseEnumMap, json['phase']),
      awaiting: AwaitingInput.fromJson(
        json['awaiting'] as Map<String, dynamic>,
      ),
      hint: HintState.fromJson(json['hint'] as Map<String, dynamic>),
      progress: json['progress'] == null
          ? null
          : TutorProgress.fromJson(json['progress'] as Map<String, dynamic>),
      outcome: json['outcome'] == null
          ? null
          : SessionOutcome.fromJson(json['outcome'] as Map<String, dynamic>),
      $type: json['event'] as String?,
    );

Map<String, dynamic> _$TurnCompletedToJson(TurnCompleted instance) =>
    <String, dynamic>{
      'turnId': instance.turnId,
      'phase': _$TutorPhaseEnumMap[instance.phase]!,
      'awaiting': instance.awaiting.toJson(),
      'hint': instance.hint.toJson(),
      'progress': ?instance.progress?.toJson(),
      'outcome': ?instance.outcome?.toJson(),
      'event': instance.$type,
    };

TutorErrorEvent _$TutorErrorEventFromJson(Map<String, dynamic> json) =>
    TutorErrorEvent(
      code: json['code'] as String,
      message: json['message'] as String,
      retryable: json['retryable'] as bool? ?? false,
      $type: json['event'] as String?,
    );

Map<String, dynamic> _$TutorErrorEventToJson(TutorErrorEvent instance) =>
    <String, dynamic>{
      'code': instance.code,
      'message': instance.message,
      'retryable': instance.retryable,
      'event': instance.$type,
    };

UnknownTutorEvent _$UnknownTutorEventFromJson(Map<String, dynamic> json) =>
    UnknownTutorEvent($type: json['event'] as String?);

Map<String, dynamic> _$UnknownTutorEventToJson(UnknownTutorEvent instance) =>
    <String, dynamic>{'event': instance.$type};
