import 'package:flutter/painting.dart';

import 'palette.dart';
import 'radix_colors.dart';

/// 科目书本统一材质。封面色用于辨认科目，不表示学情好坏。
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

  /// 轮廓先按这个弦偏差密采样（只在尺寸变化时算一次，结果缓存）。
  static const double contourTolerance = .025;

  /// 再简化到这个偏差（0.08 dp ≈ 2× 屏上 0.16 物理像素，肉眼不可见）：直边上的等距点、
  /// 圆角里多余的点都去掉，顶点数降到约四分之一，凸包 / 路径 / 光栅化一起变轻。
  /// 简化后离真实曲线最多 contourTolerance + contourSimplify。
  static const double contourSimplify = .08;
  static const double contourMaxStep = 8;
  static const int contourInitialSegments = 16;
  static const int contourMaxDepth = 16;
  static const int contourCacheSize = 4;

  /// 离中央不到这么多页（约 80 dp）的那本书，点它就进入；再远就先聚焦过去。
  /// 比第一次回弹的幅度（0.218 页）大一点，所以追着正在回弹的书点也能进。
  static const double enterReach = .3;

  /// 未选中俯视角（弧度），中央归零。
  static const double restingPitch = .34;

  static const double lift = 8;
  static const double thickness = 22;
  static const double coverThickness = 1.3;
  static const double pageInset = 1.6;
  static const double spineBulge = 2.7;
  static const int spineSegments = 8;
  // 纯黑加透明度：深色画布（Gray1）比 Gray12 还暗，用灰色做阴影会比底更亮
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
  // 除以书本高度后写入矩阵，旋转窗口/大字号保持同一视角。
  static const double perspectiveDepth = .24;
}
