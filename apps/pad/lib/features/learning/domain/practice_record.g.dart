// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_record.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PracticeRecord _$PracticeRecordFromJson(Map<String, dynamic> json) =>
    _PracticeRecord(
      id: json['id'] as String,
      problemId: json['problemId'] as String,
      kpIds: (json['kpIds'] as List<dynamic>).map((e) => e as String).toList(),
      outcome: $enumDecode(_$PracticeOutcomeEnumMap, json['outcome']),
      difficulty: (json['difficulty'] as num).toInt(),
      type: $enumDecode(_$ProblemTypeEnumMap, json['type']),
      source: $enumDecode(_$PracticeSourceEnumMap, json['source']),
      at: DateTime.parse(json['at'] as String),
      setId: json['setId'] as String?,
      evidenceKind:
          $enumDecodeNullable(_$EvidenceKindEnumMap, json['evidenceKind']) ??
          EvidenceKind.objective,
      evidenceApplied: json['evidenceApplied'] as bool? ?? true,
      viaTutor: json['viaTutor'] as bool? ?? false,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      hintLevel: (json['hintLevel'] as num?)?.toInt() ?? 0,
      skills:
          (json['skills'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const <String>[],
      itemB: (json['itemB'] as num?)?.toDouble(),
      selectionId: json['selectionId'] as String?,
      fast: json['fast'] as bool? ?? false,
    );

Map<String, dynamic> _$PracticeRecordToJson(_PracticeRecord instance) =>
    <String, dynamic>{
      'id': instance.id,
      'problemId': instance.problemId,
      'kpIds': instance.kpIds,
      'outcome': _$PracticeOutcomeEnumMap[instance.outcome]!,
      'difficulty': instance.difficulty,
      'type': _$ProblemTypeEnumMap[instance.type]!,
      'source': _$PracticeSourceEnumMap[instance.source]!,
      'at': instance.at.toIso8601String(),
      'setId': ?instance.setId,
      'evidenceKind': _$EvidenceKindEnumMap[instance.evidenceKind]!,
      'evidenceApplied': instance.evidenceApplied,
      'viaTutor': instance.viaTutor,
      'durationMs': instance.durationMs,
      'hintLevel': instance.hintLevel,
      'skills': instance.skills,
      'itemB': ?instance.itemB,
      'selectionId': ?instance.selectionId,
      'fast': instance.fast,
    };

const _$PracticeOutcomeEnumMap = {
  PracticeOutcome.independent: 'independent',
  PracticeOutcome.helped: 'helped',
  PracticeOutcome.tutored: 'tutored',
  PracticeOutcome.wrong: 'wrong',
  PracticeOutcome.skipped: 'skipped',
};

const _$ProblemTypeEnumMap = {
  ProblemType.choice: 'choice',
  ProblemType.fill: 'fill',
  ProblemType.solve: 'solve',
};

const _$PracticeSourceEnumMap = {
  PracticeSource.recommend: 'recommend',
  PracticeSource.challenge: 'challenge',
  PracticeSource.chapter: 'chapter',
  PracticeSource.diagnostic: 'diagnostic',
  PracticeSource.tutor: 'tutor',
  PracticeSource.review: 'review',
  PracticeSource.classroom: 'classroom',
};

const _$EvidenceKindEnumMap = {
  EvidenceKind.objective: 'objective',
  EvidenceKind.selfAssessment: 'selfAssessment',
  EvidenceKind.activityOnly: 'activityOnly',
};
