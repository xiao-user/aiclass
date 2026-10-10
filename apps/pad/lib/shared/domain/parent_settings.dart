import 'package:freezed_annotation/freezed_annotation.dart';

import 'enums.dart';

part 'parent_settings.freezed.dart';
part 'parent_settings.g.dart';

/// 家长设置。讲题（提示严格度）和护眼（时长、休息间隔）都会读取它，所以放在 shared。
@freezed
abstract class ParentSettings with _$ParentSettings {
  const factory ParentSettings({
    /// 每日使用上限（分钟），0 表示不限。
    @Default(90) int dailyLimitMinutes,
    @Default(30) int breakIntervalMinutes,
    @Default(HintStrictness.standard) HintStrictness hintStrictness,

    /// 允许播放音效。家长关掉就是总开关：孩子自己的音效开关不再起作用（触感不受影响）。
    @Default(true) bool soundAllowed,

    /// 每天最多练几组（只管练习，不管错题复习），0 表示不限。
    @Default(0) int dailySetLimit,
  }) = _ParentSettings;

  factory ParentSettings.fromJson(Map<String, dynamic> json) =>
      _$ParentSettingsFromJson(json);

  static const dailyLimitOptions = [30, 60, 90, 120, 0];
  static const breakIntervalOptions = [15, 20, 30, 45, 60];
  static const dailySetLimitOptions = [0, 2, 3, 4, 5];
}
