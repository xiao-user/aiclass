import 'package:flutter/painting.dart';

import 'palette.dart';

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

  /// 页面底的竖向渐变（偏蓝炭灰），保持中性、不染绿。
  static const Color backdropTop = Color(0xFF171B26);
  static const Color backdropBottom = Color(0xFF11151F);

  /// 两团低亮度冷蓝光，保持背景层次，不混入绿色。
  static const Color glowTop = Color(0xFF425B86);
  static const Color glowBottom = Color(0xFF294C74);

  /// 主块与次块的统一平涂底色。
  static const Color highlightFill = AppPalette.brand;
  static const Color onHighlight = AppPalette.paperWhite;
  static const Color blockFill = Color(0xFF262B36);
  static const Color blockAccent = AppPalette.brand;

  // ---- 文字 ----

  /// 块上的标题。
  static const Color onHub = Color(0xFFFFFFFF);

  /// 块上的说明（86% 白：再淡对比度就不够了）。
  static const Color onHubSecondary = Color(0xDBFFFFFF);

  /// 背景上的标签（坞里的小字、没选中的页签）：64% 白。
  static const Color onHubMuted = Color(0xA3FFFFFF);

  // ---- 图谱徽章：来自用户提供的蓝色圆角六边形参考，独立于通用品牌蓝 ----
  static const Color graphBadgeBlue = Color(0xFF136AF4);
  static const Color graphBadgeNeutral = Color(0xFF748596);
  static const Color graphBadgeBottom = Color(0xFF61A8F6);
  static const Color graphBadgeShell = Color(0xFF0048A3);
  static const Color graphBadgeGlow = Color(0xFF005ACB);
  static const Color graphBadgeRim = Color(0xFFC8DAFC);
  static const Color graphBadgeStarTop = Color(0xFFECF3FF);
  static const Color graphBadgeStarBottom = Color(0xFFA5C8F9);
  static const Color graphLink = Color(0xFF7892B0);
  static const Color graphLinkSelected = Color(0xFF82C4F6);
  static const Color graphLinkDownstream = Color(0xFF95AAC4);

  /// 稀疏星空：冷蓝为主，少量冰白与暖色亮点。
  static const Color graphStarBlue = Color(0xFF388DB8);
  static const Color graphStarIce = Color(0xFFB9D6E4);
  static const Color graphStarWarm = Color(0xFFD29456);

  // ---- 玻璃与胶囊 ----

  /// 块上的胶囊：白 24%，文字和图标统一白色。
  static const Color chipFill = Color(0x3DFFFFFF);
  static const Color onChip = Color(0xFF0F2434);

  /// 图谱未选中筛选胶囊：黑 24%，保留原有紧凑深色呈现。
  static const Color graphChipFill = Color(0x3D000000);

  /// 顶带的状态胶囊底：白 10%。
  static const Color glassFill = Color(0x1AFFFFFF);

  /// 比 [glassFill] 亮一档的玻璃：白 18%。按下去的胶囊和卡片、进度条和环的底圈用它。
  /// （枢纽页的块、卡片、胶囊都没有描边，所以它只做填充。）
  static const Color glassStrong = Color(0x2EFFFFFF);

  /// 选中的玻璃胶囊（年级、筛选）：白 22%。
  static const Color selectedFill = Color(0x38FFFFFF);

  /// 一整块深色玻璃的底：深靛蓝 55%。图谱的节点区（后层）用它，没有描边。
  static const Color panelFill = Color(0xA6111622);

  /// 叠在画布上的前层面板的底：深靛蓝 94%，几乎不透——后面的节点透出来会和面板上的字打架。
  /// 图谱的详情面板用它，靠柔和的投影和后层分开（没有描边）。
  static const Color overlayFill = Color(0xFA1B2030);

  /// 前层面板的投影：黑 45%。
  static const Color overlayShadow = Color(0x73000000);

  /// 按压时盖在块上的提亮：白 6%。
  static const Color pressedOverlay = Color(0x0FFFFFFF);

  /// 背景图的主题色过渡：底部 80% 不透明度，到中部完全透明。
  static final Color artTintBottom = AppPalette.brand.withValues(alpha: 0.8);
  static final Color artTintTop = AppPalette.brand.withValues(alpha: 0);

  /// 插图占位块：白 8% 的底、白 24% 的线（占位的虚框，素材放进去就没了，是唯一留着线的地方）。
  static const Color placeholderFill = Color(0x14FFFFFF);
  static const Color placeholderStroke = Color(0x3DFFFFFF);

  // ---- 行动胶囊（整屏唯一"响亮"的颜色） ----

  /// 明亮天蓝的渐变，白字，与实色按钮一致。
  static const Color actionTop = Color(0xFF49C0F8);
  static const Color actionBottom = Color(0xFF1CB0F6);
  static const Color onAction = Color(0xFFFFFFFF);
}

/// 功能块的纯色：按入口固定，蓝色直接引用系统品牌色。
/// 色块白字沿用用户指定的搭配；不渲染空间渐变。
enum HubHue {
  /// 练习、下一步（品牌色）。
  blue(AppPalette.brand),

  /// 学习（首页）、继续上次。
  indigo(AppPalette.brand),

  /// 知识图谱、挑战。
  violet(Color(0xFF8752EB)),

  /// 按章节练、我的。
  cyan(Color(0xFF14B8CF)),

  /// 本周进步、已掌握。
  emerald(Color(0xFF16BCAA)),

  /// 复习。
  amber(Color(0xFFF39A28)),

  /// 错题。
  coral(Color(0xFFD65C78)),

  /// 试一试、家长模式。
  rose(Color(0xFFB465C7));

  const HubHue(this.fill);

  final Color fill;
}
