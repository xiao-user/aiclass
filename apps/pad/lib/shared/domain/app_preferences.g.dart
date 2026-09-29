// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_preferences.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AppPreferences _$AppPreferencesFromJson(Map<String, dynamic> json) =>
    _AppPreferences(
      warmFilter: json['warmFilter'] as bool? ?? false,
      textScale:
          $enumDecodeNullable(_$TextScaleOptionEnumMap, json['textScale']) ??
          TextScaleOption.standard,
      soundEnabled: json['soundEnabled'] as bool? ?? true,
      saveProblemImages: json['saveProblemImages'] as bool? ?? true,
      demoTried: json['demoTried'] as bool? ?? false,
    );

Map<String, dynamic> _$AppPreferencesToJson(_AppPreferences instance) =>
    <String, dynamic>{
      'warmFilter': instance.warmFilter,
      'textScale': _$TextScaleOptionEnumMap[instance.textScale]!,
      'soundEnabled': instance.soundEnabled,
      'saveProblemImages': instance.saveProblemImages,
      'demoTried': instance.demoTried,
    };

const _$TextScaleOptionEnumMap = {
  TextScaleOption.standard: 'standard',
  TextScaleOption.large: 'large',
  TextScaleOption.extraLarge: 'extraLarge',
};
