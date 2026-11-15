import 'package:freezed_annotation/freezed_annotation.dart';

import '../../design_system/design_system.dart' show SoundVolume;
import 'enums.dart';

part 'app_preferences.freezed.dart';
part 'app_preferences.g.dart';

/// 学生自己可以改的偏好设置。
@freezed
abstract class AppPreferences with _$AppPreferences {
  const factory AppPreferences({
    @Default(false) bool warmFilter,
    @Default(TextScaleOption.standard) TextScaleOption textScale,
    @Default(true) bool soundEnabled,

    /// 音效的音量档：标准 / 轻。
    @Default(SoundVolume.standard) SoundVolume soundVolume,

    /// 触感反馈（振动）。声音静音时段触感照常。
    @Default(true) bool hapticsEnabled,
    @Default(true) bool saveProblemImages,

    /// 首页「试一试」卡片：完成一次讲题后不再显示。
    @Default(false) bool demoTried,

    /// 拍题时拿稳了自动拍并播放扫描动画（capture.md「自动扫描」）；相机页顶部右侧可以关。
    @Default(true) bool autoScan,

    /// 板书讲解边讲边念（explain.md「语音讲解」）：学生在字幕区点喇叭时记下的选择。
    /// 不受音效开关管；家长关声音、安静时段、读屏开着时另有规则（`explainVoiceOnEntry`）。
    @Default(true) bool explainVoice,

    /// 练习和图谱当前看的科目（两个页面共用，docs/product/features/subjects.md）。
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
