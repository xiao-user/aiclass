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
      soundVolume:
          $enumDecodeNullable(_$SoundVolumeEnumMap, json['soundVolume']) ??
          SoundVolume.standard,
      hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
      saveProblemImages: json['saveProblemImages'] as bool? ?? true,
      demoTried: json['demoTried'] as bool? ?? false,
      autoScan: json['autoScan'] as bool? ?? true,
      explainVoice: json['explainVoice'] as bool? ?? true,
      practiceSubject:
          $enumDecodeNullable(
            _$SubjectEnumMap,
            json['practiceSubject'],
            unknownValue: Subject.math,
          ) ??
          Subject.math,
    );

Map<String, dynamic> _$AppPreferencesToJson(_AppPreferences instance) =>
    <String, dynamic>{
      'warmFilter': instance.warmFilter,
      'textScale': _$TextScaleOptionEnumMap[instance.textScale]!,
      'soundEnabled': instance.soundEnabled,
      'soundVolume': _$SoundVolumeEnumMap[instance.soundVolume]!,
      'hapticsEnabled': instance.hapticsEnabled,
      'saveProblemImages': instance.saveProblemImages,
      'demoTried': instance.demoTried,
      'autoScan': instance.autoScan,
      'explainVoice': instance.explainVoice,
      'practiceSubject': _$SubjectEnumMap[instance.practiceSubject]!,
    };

const _$TextScaleOptionEnumMap = {
  TextScaleOption.standard: 'standard',
  TextScaleOption.large: 'large',
  TextScaleOption.extraLarge: 'extraLarge',
};

const _$SoundVolumeEnumMap = {
  SoundVolume.standard: 'standard',
  SoundVolume.light: 'light',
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
