// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'knowledge_point.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_KnowledgePoint _$KnowledgePointFromJson(Map<String, dynamic> json) =>
    _KnowledgePoint(
      id: json['id'] as String,
      name: json['name'] as String,
      grade: $enumDecode(_$GradeEnumMap, json['grade']),
      chapter: json['chapter'] as String,
      prerequisiteIds:
          (json['prerequisiteIds'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
    );

Map<String, dynamic> _$KnowledgePointToJson(_KnowledgePoint instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'grade': _$GradeEnumMap[instance.grade]!,
      'chapter': instance.chapter,
      'prerequisiteIds': instance.prerequisiteIds,
    };

const _$GradeEnumMap = {
  Grade.grade7: 'grade7',
  Grade.grade8: 'grade8',
  Grade.grade9: 'grade9',
};
