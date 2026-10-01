import 'package:flutter/painting.dart';

/// 原始色值。只有设计系统内部（主题、`AppColors`）引用；页面通过 `ColorScheme`、
/// `AppColors` 和 `AppTone` 取色。色值说明见 docs/product/03-design-system.md 第 2.1 节。
abstract final class AppPalette {
  /// 品牌色：晴空蓝。白字对比度 5.17，作为文字放在纸张底上 4.87，都满足 WCAG AA。
  static const Color brand = Color(0xFF3562E8);

  /// 深色主题的主色：降低亮度和饱和度，晚上不刺眼。
  static const Color brandOnDark = Color(0xFF9DB5FF);

  /// 纸张白：比纯白暖一点，长时间看更舒服。
  static const Color paperWhite = Color(0xFFFAF8F4);

  /// 暖色护眼叠加层。
  static const Color warmFilter = Color(0xFFFFB347);
}

/// 相机、框题是深色专属界面（不随系统主题变化），颜色都在这里。
abstract final class AppCameraColors {
  static const Color background = Color(0xFF000000);
  static const Color onBackground = Color(0xFFFFFFFF);

  /// 深色底上的次要文字和图标。
  static const Color onBackgroundMuted = Color(0xB3FFFFFF);

  /// 半透明遮罩：提示条、加载遮罩、图标按钮底。
  static const Color overlay = Color(0x8A000000);

  /// 预览里实时标出的纸张：边线和角点。画在白纸上，要用饱和的品牌蓝才看得清
  /// （深色主题的浅蓝在白纸上几乎看不出来）。
  static const Color detection = AppPalette.brand;

  /// 预览里实时标出的纸张：里面的半透明填充（[detection] 的 20%）。
  static const Color detectionFill = Color(0x333562E8);

  /// 框题时选区外压暗。
  static const Color cropScrim = Color(0x88000000);

  /// 框题拖拽手柄的投影。
  static const Color handleShadow = Color(0x61000000);
}
