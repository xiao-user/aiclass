// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'problem.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Problem _$ProblemFromJson(Map<String, dynamic> json) => _Problem(
  id: json['id'] as String,
  subject:
      $enumDecodeNullable(_$SubjectEnumMap, json['subject']) ?? Subject.math,
  grade: $enumDecodeNullable(_$GradeEnumMap, json['grade']),
  type:
      $enumDecodeNullable(_$ProblemTypeEnumMap, json['type']) ??
      ProblemType.solve,
  stem: json['stem'] as String,
  options:
      (json['options'] as List<dynamic>?)
          ?.map((e) => ProblemOption.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ProblemOption>[],
  figures:
      (json['figures'] as List<dynamic>?)
          ?.map((e) => ProblemFigure.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ProblemFigure>[],
  knowledgePointIds:
      (json['knowledgePointIds'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const <String>[],
  imagePath: json['imagePath'] as String?,
  bankHit: json['bankHit'] as bool? ?? false,
  origin:
      $enumDecodeNullable(
        _$ProblemOriginEnumMap,
        json['origin'],
        unknownValue: ProblemOrigin.bank,
      ) ??
      ProblemOrigin.bank,
  answerStatus: json['answerStatus'] as String?,
);

Map<String, dynamic> _$ProblemToJson(_Problem instance) => <String, dynamic>{
  'id': instance.id,
  'subject': _$SubjectEnumMap[instance.subject]!,
  'grade': ?_$GradeEnumMap[instance.grade],
  'type': _$ProblemTypeEnumMap[instance.type]!,
  'stem': instance.stem,
  'options': instance.options.map((e) => e.toJson()).toList(),
  'figures': instance.figures.map((e) => e.toJson()).toList(),
  'knowledgePointIds': instance.knowledgePointIds,
  'imagePath': ?instance.imagePath,
  'bankHit': instance.bankHit,
  'origin': _$ProblemOriginEnumMap[instance.origin]!,
  'answerStatus': ?instance.answerStatus,
};

const _$SubjectEnumMap = {
  Subject.math: 'math',
  Subject.physics: 'physics',
  Subject.chemistry: 'chemistry',
  Subject.chinese: 'chinese',
  Subject.english: 'english',
  Subject.biology: 'biology',
  Subject.history: 'history',
  Subject.geography: 'geography',
  Subject.morality: 'morality',
};

const _$GradeEnumMap = {
  Grade.grade7: 'grade7',
  Grade.grade8: 'grade8',
  Grade.grade9: 'grade9',
};

const _$ProblemTypeEnumMap = {
  ProblemType.choice: 'choice',
  ProblemType.fill: 'fill',
  ProblemType.solve: 'solve',
};

const _$ProblemOriginEnumMap = {
  ProblemOrigin.bank: 'bank',
  ProblemOrigin.ai: 'ai',
};

_ProblemOption _$ProblemOptionFromJson(Map<String, dynamic> json) =>
    _ProblemOption(key: json['key'] as String, text: json['text'] as String);

Map<String, dynamic> _$ProblemOptionToJson(_ProblemOption instance) =>
    <String, dynamic>{'key': instance.key, 'text': instance.text};

_ProblemFigure _$ProblemFigureFromJson(Map<String, dynamic> json) =>
    _ProblemFigure(
      id: json['id'] as String,
      url: json['url'] as String?,
      localPath: json['localPath'] as String?,
      caption: json['caption'] as String?,
    );

Map<String, dynamic> _$ProblemFigureToJson(_ProblemFigure instance) =>
    <String, dynamic>{
      'id': instance.id,
      'url': ?instance.url,
      'localPath': ?instance.localPath,
      'caption': ?instance.caption,
    };
