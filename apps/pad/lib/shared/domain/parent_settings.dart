import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'parent_settings.freezed.dart';
part 'parent_settings.g.dart';

@freezed
abstract class ParentSettings with _$ParentSettings {
  const factory ParentSettings({
    @Default(90) int dailyLimitMinutes,
    @Default(30) int breakIntervalMinutes,
    @Default(HintStrictness.standard) HintStrictness hintStrictness,

    @Default(true) bool soundAllowed,

    @Default(0) int dailySetLimit,
  }) = _ParentSettings;

  factory ParentSettings.fromJson(Map<String, dynamic> json) =>
      _$ParentSettingsFromJson(json);

  static const dailyLimitOptions = [30, 60, 90, 120, 0];
  static const breakIntervalOptions = [15, 20, 30, 45, 60];
  static const dailySetLimitOptions = [0, 2, 3, 4, 5];
}
