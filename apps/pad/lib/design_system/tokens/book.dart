import 'package:flutter/painting.dart';

import 'palette.dart';
import 'radix_colors.dart';

enum AppBookColor {
  green(AppPalette.success, AppRadixLight.green12),
  orange(AppPalette.orange, AppRadixLight.orange12),
  blue(AppPalette.brand, AppRadixLight.blue12),
  violet(AppPalette.summary, AppRadixLight.purple12),
  rose(AppPalette.corrective, AppRadixLight.red12);

  const AppBookColor(this.accent, this.ink);
  final Color accent, ink;
  Color get cover => Color.lerp(accent, ink, AppBookMetrics.coverShade)!;
  Color get foot => Color.lerp(accent, ink, AppBookMetrics.footShade)!;
  Color get foreground => AppPalette.paperWhite;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [cover, Color.lerp(cover, foot, .36)!, foot],
    stops: const [0, .42, 1],
  );
}

abstract final class AppBookMetrics {
  static const double width = 220;
  static const double gap = 44;
  static const double restingScale = .88;
  static const double aspectRatio = .71;
  static const double coverShade = .50;
  static const double footShade = .96;
  static const double minStageHeight = 310;
  static const double maxStageHeight = 440;
  static const double maxViewportFraction = .82;
  static const double portraitWidthShare = .29;
  static const double spineShare = .054;
  static const double spineHighlight = .55;
  static const double spineShade = .50;
  static const double surfaceGrainAlpha = .018;
  static const double surfaceGrainSpacing = 2.8;
  static const double surfaceGrainWidth = .5;

  static const double contourTolerance = .025;

  static const double contourSimplify = .08;
  static const double contourMaxStep = 8;
  static const int contourInitialSegments = 16;
  static const int contourMaxDepth = 16;
  static const int contourCacheSize = 4;

  static const double enterReach = .3;

  static const double restingPitch = .34;

  static const double lift = 8;
  static const double thickness = 22;
  static const double coverThickness = 1.3;
  static const double pageInset = 1.6;
  static const double spineBulge = 2.7;
  static const int spineSegments = 8;
  static const Color shadow = AppPalette.black;
  static final Color selectedShadow = Color.lerp(
    shadow,
    AppPalette.brandInk,
    .12,
  )!;
  static const double restingShadowOffsetX = 1;
  static const double restingShadowOffsetY = 2;
  static const double selectedShadowOffsetX = 24;
  static const double selectedShadowOffsetY = 38;
  static const double selectedShadowWidth = .88;
  static const double selectedShadowHeight = .92;
  static const double restingShadowBlur = 3.5;
  static const double selectedShadowBlur = 5;
  static const double restingShadowAlpha = .20;
  static const double liftedShadowAlpha = .24;
  static const double perspectiveDepth = .24;
}
