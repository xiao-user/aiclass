// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'parent_settings.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_ParentSettings _$ParentSettingsFromJson(
  Map<String, dynamic> json,
) => _ParentSettings(
  dailyLimitMinutes: (json['dailyLimitMinutes'] as num?)?.toInt() ?? 90,
  breakIntervalMinutes: (json['breakIntervalMinutes'] as num?)?.toInt() ?? 30,
  hintStrictness:
      $enumDecodeNullable(_$HintStrictnessEnumMap, json['hintStrictness']) ??
      HintStrictness.standard,
  soundAllowed: json['soundAllowed'] as bool? ?? true,
  dailySetLimit: (json['dailySetLimit'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$ParentSettingsToJson(_ParentSettings instance) =>
    <String, dynamic>{
      'dailyLimitMinutes': instance.dailyLimitMinutes,
      'breakIntervalMinutes': instance.breakIntervalMinutes,
      'hintStrictness': _$HintStrictnessEnumMap[instance.hintStrictness]!,
      'soundAllowed': instance.soundAllowed,
      'dailySetLimit': instance.dailySetLimit,
    };

const _$HintStrictnessEnumMap = {
  HintStrictness.lenient: 'lenient',
  HintStrictness.standard: 'standard',
  HintStrictness.strict: 'strict',
};
