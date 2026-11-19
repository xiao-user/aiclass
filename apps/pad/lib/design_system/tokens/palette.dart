import 'package:flutter/painting.dart';

import 'radix_colors.dart';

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

abstract final class AppStudyColors {
  static const Color background = AppRadixDark.gray3;
  static const Color current = AppRadixDark.grayA10;
  static const Color pending = AppRadixDark.grayA8;
  static const Color headerSurface = AppRadixDark.grayA5;
}

abstract final class AppTutorColors {
  static const Color capsuleOverlay = AppRadixLight.grayA3;
}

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

abstract final class AppInkExportColors {
  static const Color paper = AppPalette.paperWhite;
  static const Color black = AppPalette.black;
  static const Color blue = AppRadixLight.blue12;
  static const Color red = AppRadixLight.red11;
}
