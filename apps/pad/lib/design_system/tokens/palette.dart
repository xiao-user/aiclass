import 'package:flutter/painting.dart';

import 'radix_colors.dart';

/// 兼容的语义原语入口；彩色值全部引用 Radix，页面使用主题 / AppTone。
/// 黑、白和透明是图像、纸面及遮罩必需的原语，不另建彩色色板。
abstract final class AppPalette {
  static const Color black = Color(0xFF000000);
  static const Color paperWhite = Color(0xFFFFFFFF);
  static const Color transparent = Color(0x00000000);

  static const Color brand = AppRadixLight.blue9;
  static const Color brandOnDark = AppRadixDark.blue9;
  static const Color brandInk = AppRadixLight.blue12;
  static const Color onBrand = paperWhite;
  static const Color onBrandMarker = black;
  static const Color brandEdge = AppRadixLight.blue10;
  static const Color success = AppRadixLight.green9;
  static const Color onSuccessMarker = black;
  static const Color confident = AppRadixLight.mint11;
  static const Color onConfidentMarker = paperWhite;
  static const Color hint = AppRadixLight.amber9;
  static const Color onHintMarker = AppRadixLight.gray12;
  static const Color corrective = AppRadixLight.red9;
  static const Color onCorrectiveMarker = black;
  static const Color summary = AppRadixLight.purple9;
  static const Color onSummaryMarker = paperWhite;
  static const Color orange = AppRadixLight.orange9;
  static const Color warmFilter = AppRadixLight.orange9;
}

/// 工作区固定深色，以对应的 Dark Gray / Alpha 呈现。
abstract final class AppStudyColors {
  static const Color background = AppRadixDark.gray3;
  static const Color current = AppRadixDark.grayA10;
  static const Color pending = AppRadixDark.grayA8;
  static const Color headerSurface = AppRadixDark.grayA5;
}

abstract final class AppTutorColors {
  static const Color capsuleOverlay = AppRadixLight.grayA3;
}

/// 相机、框题固定深色；检测框使用可在白纸上辨认的浅色主题正文蓝。
abstract final class AppCameraColors {
  static const Color background = AppPalette.black;
  static const Color onBackground = AppPalette.paperWhite;
  static const Color onBackgroundMuted = AppRadixDark.gray11;
  static const Color overlay = AppRadixLight.grayA10;
  static const Color detection = AppPalette.brandInk;
  static final Color detectionFill = detection.withValues(alpha: 0.2);
  static const Color cropScrim = AppRadixLight.grayA10;
  static const Color handleShadow = AppRadixLight.grayA8;
}

/// 识别导出的纸墨不随主题切换；深蓝 / 红取 Radix 高对比文字阶。
abstract final class AppInkExportColors {
  static const Color paper = AppPalette.paperWhite;
  static const Color black = AppPalette.black;
  static const Color blue = AppRadixLight.blue12;
  static const Color red = AppRadixLight.red11;
}
