import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_preferences.freezed.dart';
part 'app_preferences.g.dart';

/// 学生自己可以改的偏好设置。
@freezed
abstract class AppPreferences with _$AppPreferences {
  const factory AppPreferences({
    @Default(false) bool warmFilter,
    @Default(TextScaleOption.standard) TextScaleOption textScale,
    @Default(true) bool soundEnabled,
    @Default(true) bool saveProblemImages,

    /// 首页「试一试」卡片：完成一次讲题后不再显示。
    @Default(false) bool demoTried,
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
