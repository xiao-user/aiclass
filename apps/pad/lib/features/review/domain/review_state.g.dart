// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'review_state.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ReviewState _$ReviewStateFromJson(Map<String, dynamic> json) => _ReviewState(
  level: (json['level'] as num?)?.toInt() ?? 0,
  dueAt: DateTime.parse(json['dueAt'] as String),
  history:
      (json['history'] as List<dynamic>?)
          ?.map((e) => ReviewRecord.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ReviewRecord>[],
);

Map<String, dynamic> _$ReviewStateToJson(_ReviewState instance) =>
    <String, dynamic>{
      'level': instance.level,
      'dueAt': instance.dueAt.toIso8601String(),
      'history': instance.history.map((e) => e.toJson()).toList(),
    };

_ReviewRecord _$ReviewRecordFromJson(Map<String, dynamic> json) =>
    _ReviewRecord(
      at: DateTime.parse(json['at'] as String),
      outcome: $enumDecode(_$ReviewOutcomeEnumMap, json['outcome']),
      level: (json['level'] as num).toInt(),
    );

Map<String, dynamic> _$ReviewRecordToJson(_ReviewRecord instance) =>
    <String, dynamic>{
      'at': instance.at.toIso8601String(),
      'outcome': _$ReviewOutcomeEnumMap[instance.outcome]!,
      'level': instance.level,
    };

const _$ReviewOutcomeEnumMap = {
  ReviewOutcome.independent: 'independent',
  ReviewOutcome.withHelp: 'withHelp',
  ReviewOutcome.wrong: 'wrong',
};
