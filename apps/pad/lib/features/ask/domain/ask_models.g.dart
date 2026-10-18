// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ask_models.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AskContext _$AskContextFromJson(Map<String, dynamic> json) => _AskContext(
  grade: $enumDecode(_$GradeEnumMap, json['grade']),
  textbook: $enumDecode(_$TextbookEditionEnumMap, json['textbook']),
  knowledgeStates:
      (json['knowledgeStates'] as List<dynamic>?)
          ?.map((e) => AskKnowledgeState.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <AskKnowledgeState>[],
  mistakes:
      (json['mistakes'] as List<dynamic>?)
          ?.map((e) => AskMistakeSummary.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <AskMistakeSummary>[],
);

Map<String, dynamic> _$AskContextToJson(
  _AskContext instance,
) => <String, dynamic>{
  'grade': _$GradeEnumMap[instance.grade]!,
  'textbook': _$TextbookEditionEnumMap[instance.textbook]!,
  'knowledgeStates': instance.knowledgeStates.map((e) => e.toJson()).toList(),
  'mistakes': instance.mistakes.map((e) => e.toJson()).toList(),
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

_AskKnowledgeState _$AskKnowledgeStateFromJson(Map<String, dynamic> json) =>
    _AskKnowledgeState(
      knowledgePointId: json['knowledgePointId'] as String,
      mastery: (json['mastery'] as num).toDouble(),
      evidenceCount: (json['evidenceCount'] as num).toDouble(),
      status: json['status'] as String?,
    );

Map<String, dynamic> _$AskKnowledgeStateToJson(_AskKnowledgeState instance) =>
    <String, dynamic>{
      'knowledgePointId': instance.knowledgePointId,
      'mastery': instance.mastery,
      'evidenceCount': instance.evidenceCount,
      'status': ?instance.status,
    };

_AskMistakeSummary _$AskMistakeSummaryFromJson(Map<String, dynamic> json) =>
    _AskMistakeSummary(
      knowledgePointId: json['knowledgePointId'] as String,
      count: (json['count'] as num).toInt(),
      causes:
          (json['causes'] as Map<String, dynamic>?)?.map(
            (k, e) => MapEntry(k, (e as num).toInt()),
          ) ??
          const <String, int>{},
    );

Map<String, dynamic> _$AskMistakeSummaryToJson(_AskMistakeSummary instance) =>
    <String, dynamic>{
      'knowledgePointId': instance.knowledgePointId,
      'count': instance.count,
      'causes': instance.causes,
    };
