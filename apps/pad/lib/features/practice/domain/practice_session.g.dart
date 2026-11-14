// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_session.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_SessionAnswer _$SessionAnswerFromJson(Map<String, dynamic> json) =>
    _SessionAnswer(
      problemId: json['problemId'] as String,
      outcome: $enumDecode(_$PracticeOutcomeEnumMap, json['outcome']),
      kpIds:
          (json['kpIds'] as List<dynamic>?)?.map((e) => e as String).toList() ??
          const <String>[],
      difficulty: (json['difficulty'] as num?)?.toInt() ?? 2,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      hintLevel: (json['hintLevel'] as num?)?.toInt() ?? 0,
      answerLabel: json['answerLabel'] as String?,
      addedToMistakes: json['addedToMistakes'] as bool? ?? false,
      viaTutor: json['viaTutor'] as bool? ?? false,
      remedialCompleted: json['remedialCompleted'] as bool? ?? false,
    );

Map<String, dynamic> _$SessionAnswerToJson(_SessionAnswer instance) =>
    <String, dynamic>{
      'problemId': instance.problemId,
      'outcome': _$PracticeOutcomeEnumMap[instance.outcome]!,
      'kpIds': instance.kpIds,
      'difficulty': instance.difficulty,
      'durationMs': instance.durationMs,
      'hintLevel': instance.hintLevel,
      'answerLabel': ?instance.answerLabel,
      'addedToMistakes': instance.addedToMistakes,
      'viaTutor': instance.viaTutor,
      'remedialCompleted': instance.remedialCompleted,
    };

const _$PracticeOutcomeEnumMap = {
  PracticeOutcome.independent: 'independent',
  PracticeOutcome.helped: 'helped',
  PracticeOutcome.tutored: 'tutored',
  PracticeOutcome.wrong: 'wrong',
  PracticeOutcome.skipped: 'skipped',
};

_PracticeSession _$PracticeSessionFromJson(Map<String, dynamic> json) =>
    _PracticeSession(
      id: json['id'] as String,
      plan: PracticeSetPlan.fromJson(json['plan'] as Map<String, dynamic>),
      startedAt: DateTime.parse(json['startedAt'] as String),
      answers:
          (json['answers'] as List<dynamic>?)
              ?.map((e) => SessionAnswer.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <SessionAnswer>[],
      before:
          (json['before'] as List<dynamic>?)
              ?.map((e) => KpMastery.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <KpMastery>[],
      finishedAt: json['finishedAt'] == null
          ? null
          : DateTime.parse(json['finishedAt'] as String),
      stop: $enumDecodeNullable(_$AdaptiveStopReasonEnumMap, json['stop']),
    );

Map<String, dynamic> _$PracticeSessionToJson(_PracticeSession instance) =>
    <String, dynamic>{
      'id': instance.id,
      'plan': instance.plan.toJson(),
      'startedAt': instance.startedAt.toIso8601String(),
      'answers': instance.answers.map((e) => e.toJson()).toList(),
      'before': instance.before.map((e) => e.toJson()).toList(),
      'finishedAt': ?instance.finishedAt?.toIso8601String(),
      'stop': ?_$AdaptiveStopReasonEnumMap[instance.stop],
    };

const _$AdaptiveStopReasonEnumMap = {
  AdaptiveStopReason.mastered: 'mastered',
  AdaptiveStopReason.spinning: 'spinning',
  AdaptiveStopReason.tooHard: 'tooHard',
  AdaptiveStopReason.exhausted: 'exhausted',
  AdaptiveStopReason.size: 'size',
  AdaptiveStopReason.offline: 'offline',
};
