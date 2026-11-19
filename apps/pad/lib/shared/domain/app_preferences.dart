import 'package:freezed_annotation/freezed_annotation.dart';

import '../../design_system/design_system.dart' show SoundVolume;
import 'enums.dart';

part 'app_preferences.freezed.dart';
part 'app_preferences.g.dart';

@freezed
abstract class AppPreferences with _$AppPreferences {
  const factory AppPreferences({
    @Default(false) bool warmFilter,
    @Default(TextScaleOption.standard) TextScaleOption textScale,
    @Default(true) bool soundEnabled,

    @Default(SoundVolume.standard) SoundVolume soundVolume,

    @Default(true) bool hapticsEnabled,
    @Default(true) bool saveProblemImages,

    @Default(false) bool demoTried,

    @Default(true) bool autoScan,

    @Default(true) bool explainVoice,

    @JsonKey(unknownEnumValue: Subject.math)
    @Default(Subject.math)
    Subject practiceSubject,
  }) = _AppPreferences;

  factory AppPreferences.fromJson(Map<String, dynamic> json) =>
      _$AppPreferencesFromJson(json);
}

enum TextScaleOption {
  standard(1),
  large(1.15),
  extraLarge(1.3);

  const TextScaleOption(this.factor);

  final double factor;
}
