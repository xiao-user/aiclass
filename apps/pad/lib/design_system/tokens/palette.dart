import 'package:flutter/painting.dart';

/// 原始色值。只有设计系统内部（主题、`AppColors`）引用；页面通过 `ColorScheme`、
/// `AppColors` 和 `AppTone` 取色。色值说明见 docs/product/03-design-system.md 第 2.1 节。
abstract final class AppPalette {
  /// 鲜亮品牌填充：Macaw 天蓝。文字和细描边使用独立可读蓝。
  static const Color brand = Color(0xFF1CB0F6);

  /// 深色主题的天蓝：适当提亮，保持暗底上的可辨性。
  static const Color brandOnDark = Color(0xFF49C0F8);

  static const Color brandInk = Color(0xFF0070A0);
  static const Color onBrand = Color(0xFFFFFFFF);
  static const Color onBrandMarker = Color(0xFF002B40);
  static const Color brandEdge = Color(0xFF1899D6);
  static const Color success = Color(0xFF58CC02);
  static const Color onSuccessMarker = Color(0xFF274A00);
  static const Color hint = Color(0xFFFFC800);
  static const Color onHintMarker = Color(0xFF624A00);
  static const Color corrective = Color(0xFFFF4B4B);
  static const Color onCorrectiveMarker = Color(0xFF4C0911);
  static const Color summary = Color(0xFFCE82FF);
  static const Color onSummaryMarker = Color(0xFF44216B);

  /// 功能区与纸张采用干净白底；护眼暖色叠加由设置单独控制。
  static const Color paperWhite = Color(0xFFFFFFFF);

  /// 暖色护眼叠加层。
  static const Color warmFilter = Color(0xFFFFB347);
}

/// 答题工作区：安静蓝灰底和两档白色进度。
abstract final class AppStudyColors {
  static const Color background = Color(0xFF24343E);
  static const Color current = Color(0x99FFFFFF);
  static const Color pending = Color(0x4DFFFFFF);
  static const Color headerSurface = Color(0x33FFFFFF);
}

/// Local treatment for the tutoring composer's button capsules.
abstract final class AppTutorColors {
  static const Color attribution = Color.from(
    alpha: 0.25,
    red: 0,
    green: 0,
    blue: 0,
  );
  static const Color capsuleOverlay = Color.from(
    alpha: 0.05,
    red: 0,
    green: 0,
    blue: 0,
  );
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
  static const Color detection = AppPalette.brandInk;

  /// 预览里实时标出的纸张：里面的半透明填充（[detection] 的 20%）。
  static const Color detectionFill = Color(0x330070A0);

  /// 框题时选区外压暗。
  static const Color cropScrim = Color(0x88000000);

  /// 框题拖拽手柄的投影。
  static const Color handleShadow = Color(0x61000000);
}
