// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'practice_daily_counts.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_PracticeDailyCounts _$PracticeDailyCountsFromJson(Map<String, dynamic> json) =>
    _PracticeDailyCounts(
      day: json['day'] as String? ?? '',
      rerolls: (json['rerolls'] as num?)?.toInt() ?? 0,
      sets: (json['sets'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$PracticeDailyCountsToJson(
  _PracticeDailyCounts instance,
) => <String, dynamic>{
  'day': instance.day,
  'rerolls': instance.rerolls,
  'sets': instance.sets,
};
