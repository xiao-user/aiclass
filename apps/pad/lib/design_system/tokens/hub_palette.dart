import 'package:flutter/painting.dart';

import 'palette.dart';
import 'radix_colors.dart';

/// 变淡的东西在绘制时把不透明度乘进颜色，不开离屏层（docs/tech/performance.md 规则 4）。
extension HubColorOpacity on Color {
  /// 颜色的透明度再乘 [opacity]（1 就是原色）。
  Color dimmed(double opacity) =>
      opacity >= 1 ? this : withValues(alpha: a * opacity);
}

/// 枢纽页（底部的坞里的五个页面）专用的色值：深色沉浸的背景、功能块的纯色、玻璃和胶囊。
///
/// 页面不直接取这里的颜色：功能块传 [HubHue]，其余由 `Hub*` 组件（design_system/hub/）自己取。
/// 枢纽页永远是深色的，不随系统的浅色 / 深色变化（和相机界面的 `AppCameraColors` 一样）。
/// 选色的依据和对比度见 docs/product/06-hub-style.md 第 3.2、3.6 节；
/// `test/design_system/hub_palette_test.dart` 覆盖中性底、玻璃面板与胶囊的对比度。
abstract final class HubPalette {
  // ---- 背景 ----

  /// 页面底：深色 Gray 2 → 1。
  static const Color backdropTop = AppRadixDark.gray2;
  static const Color backdropBottom = AppRadixDark.gray1;

  /// 两团低亮度冷蓝光，保持背景层次，不混入绿色。
  static const Color glowTop = AppRadixDark.blue7;
  static const Color glowBottom = AppRadixDark.blue5;

  /// 主块与次块的统一平涂底色。
  static const Color highlightFill = AppPalette.brand;
  static const Color onHighlight = AppPalette.paperWhite;
  static const Color blockFill = AppRadixDark.gray4;
  static const Color blockAccent = AppPalette.brand;

  // ---- 文字 ----

  /// 块上的标题。
  static const Color onHub = AppPalette.paperWhite;

  /// 块上的说明：深色 Gray 12。
  static const Color onHubSecondary = AppRadixDark.gray12;

  /// 背景上的标签（坞里的小字、没选中的页签）：深色 Gray 11。
  static const Color onHubMuted = AppRadixDark.gray11;

  // ---- 图谱徽章：保留参考材质结构，颜色统一到品牌 Blue 色阶 ----
  static const Color graphBadgeBlue = AppPalette.brand;
  static const Color graphBadgeNeutral = AppRadixDark.gray9;
  static const Color graphBadgeBottom = AppRadixDark.blue11;
  static const Color graphBadgeShell = AppRadixLight.blue12;
  static const Color graphBadgeGlow = AppRadixDark.blue8;
  static const Color graphBadgeRim = AppRadixDark.blue12;
  static const Color graphBadgeStarTop = AppRadixLight.blue2;
  static const Color graphBadgeStarBottom = AppRadixDark.blue12;
  static const Color graphLink = AppRadixDark.gray9;
  static const Color graphLinkSelected = AppRadixDark.blue11;
  static const Color graphLinkDownstream = AppRadixDark.gray11;

  /// 稀疏星空：冷蓝为主，少量冰白与暖色亮点。
  static const Color graphStarBlue = AppRadixDark.blue11;
  static const Color graphStarIce = AppRadixDark.blue12;
  static const Color graphStarWarm = AppRadixDark.amber11;

  // ---- 玻璃与胶囊 ----

  /// 块上的胶囊：深色 Gray Alpha 7，搭配深色前景。
  static const Color chipFill = AppRadixDark.grayA7;
  static const Color onChip = AppPalette.black;

  /// 图谱未选中筛选胶囊：浅色 Gray Alpha 7，保留原有紧凑深色呈现。
  static const Color graphChipFill = AppRadixLight.grayA7;

  /// 顶带的状态胶囊底：深色 Gray Alpha 4。
  static const Color glassFill = AppRadixDark.grayA4;

  /// 比 [glassFill] 亮一档的玻璃：深色 Gray Alpha 6。按下去的胶囊和卡片、进度条和环的底圈用它。
  /// （枢纽页的块、卡片、胶囊都没有描边，所以它只做填充。）
  static const Color glassStrong = AppRadixDark.grayA6;

  /// 选中的玻璃胶囊（年级、筛选）：深色 Gray Alpha 7。
  static const Color selectedFill = AppRadixDark.grayA7;

  /// 一整块深色玻璃的底：深色 Gray 2、65% 不透明度。图谱的节点区（后层）用它，没有描边。
  static final Color panelFill = AppRadixDark.gray2.withValues(alpha: 0.65);

  /// 叠在画布上的前层面板的底：深色 Gray 2，完全不透——后面的节点透出来会和面板上的字打架。
  /// 图谱的详情面板用它，靠柔和的投影和后层分开（没有描边）。
  static const Color overlayFill = AppRadixDark.gray2;

  /// 前层面板的投影：浅色 Gray Alpha 9。
  static const Color overlayShadow = AppRadixLight.grayA9;

  /// 按压时盖在块上的提亮：深色 Gray Alpha 3。
  static const Color pressedOverlay = AppRadixDark.grayA3;

  /// 背景图的主题色过渡：底部 80% 不透明度，到中部完全透明。
  static final Color artTintBottom = AppPalette.brand.withValues(alpha: 0.8);
  static final Color artTintTop = AppPalette.brand.withValues(alpha: 0);

  /// 插图占位块：深色 Gray Alpha 3 的底、Alpha 7 的线（占位的虚框，素材放进去就没了，是唯一留着线的地方）。
  static const Color placeholderFill = AppRadixDark.grayA3;
  static const Color placeholderStroke = AppRadixDark.grayA7;

  // ---- 行动胶囊（整屏唯一"响亮"的颜色） ----

  /// 明亮天蓝的渐变，白字，与实色按钮一致。
  static const Color actionTop = AppRadixDark.blue11;
  static const Color actionBottom = AppPalette.brand;
  static const Color onAction = AppPalette.paperWhite;
}

/// 功能块的纯色：按入口固定，蓝色直接引用系统品牌色。
/// 色块白字沿用用户指定的搭配；不渲染空间渐变。
enum HubHue {
  blue(AppPalette.brand),
  purple(AppPalette.summary),
  mint(AppPalette.confident),
  green(AppPalette.success),
  amber(AppPalette.hint),
  red(AppPalette.corrective),
  orange(AppPalette.orange),
  gray(AppRadixDark.gray9);

  const HubHue(this.fill);

  final Color fill;
}
