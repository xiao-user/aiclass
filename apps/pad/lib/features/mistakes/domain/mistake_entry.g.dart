// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mistake_entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_MistakeEntry _$MistakeEntryFromJson(Map<String, dynamic> json) =>
    _MistakeEntry(
      id: json['id'] as String,
      problem: Problem.fromJson(json['problem'] as Map<String, dynamic>),
      source: $enumDecode(_$MistakeSourceEnumMap, json['source']),
      sessionId: json['sessionId'] as String?,
      knowledgePointIds:
          (json['knowledgePointIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      errorCause: $enumDecodeNullable(_$ErrorCauseEnumMap, json['errorCause']),
      diagnosis: json['diagnosis'] as String?,
      focusSkill: json['focusSkill'] as String?,
      tutorRecap: json['tutorRecap'] as String?,
      finalAnswer: json['finalAnswer'] as String?,
      methodPoints:
          (json['methodPoints'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      explanationNote: json['explanationNote'] as String?,
      explanationImagePaths:
          (json['explanationImagePaths'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      createdAt: DateTime.parse(json['createdAt'] as String),
      masteredAt: json['masteredAt'] == null
          ? null
          : DateTime.parse(json['masteredAt'] as String),
      review: ReviewState.fromJson(json['review'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$MistakeEntryToJson(_MistakeEntry instance) =>
    <String, dynamic>{
      'id': instance.id,
      'problem': instance.problem.toJson(),
      'source': _$MistakeSourceEnumMap[instance.source]!,
      'sessionId': ?instance.sessionId,
      'knowledgePointIds': instance.knowledgePointIds,
      'errorCause': ?_$ErrorCauseEnumMap[instance.errorCause],
      'diagnosis': ?instance.diagnosis,
      'focusSkill': ?instance.focusSkill,
      'tutorRecap': ?instance.tutorRecap,
      'finalAnswer': ?instance.finalAnswer,
      'methodPoints': instance.methodPoints,
      'explanationNote': ?instance.explanationNote,
      'explanationImagePaths': instance.explanationImagePaths,
      'createdAt': instance.createdAt.toIso8601String(),
      'masteredAt': ?instance.masteredAt?.toIso8601String(),
      'review': instance.review.toJson(),
    };

const _$MistakeSourceEnumMap = {
  MistakeSource.tutor: 'tutor',
  MistakeSource.manual: 'manual',
  MistakeSource.grading: 'grading',
  MistakeSource.practice: 'practice',
  MistakeSource.classroom: 'classroom',
};

const _$ErrorCauseEnumMap = {
  ErrorCause.misread: 'misread',
  ErrorCause.concept: 'concept',
  ErrorCause.method: 'method',
  ErrorCause.calculation: 'calculation',
  ErrorCause.careless: 'careless',
};
