import 'package:flutter/painting.dart';

/// 枢纽页（底部的坞里的五个页面）专用的色值：深色沉浸的背景、功能块的渐变、玻璃和胶囊。
///
/// 页面不直接取这里的颜色：功能块传 [HubHue]，其余由 `Hub*` 组件（design_system/hub/）自己取。
/// 枢纽页永远是深色的，不随系统的浅色 / 深色变化（和相机界面的 `AppCameraColors` 一样）。
/// 选色的依据和对比度见 docs/product/06-hub-style.md 第 3.2、3.6 节；
/// `test/design_system/hub_palette_test.dart` 保证每一组文字都 ≥ 4.5:1。
abstract final class HubPalette {
  // ---- 背景 ----

  /// 页面底的竖向渐变（靛蓝）。白字对比度 15 / 18。
  static const Color backdropTop = Color(0xFF1B1F58);
  static const Color backdropBottom = Color(0xFF0E1136);

  /// 三团模糊的光：右上紫、左下蓝、中间一点青。
  static const Color glowViolet = Color(0xFF7C5CFF);
  static const Color glowBlue = Color(0xFF2F6BFF);
  static const Color glowTeal = Color(0xFF19C2C9);

  // ---- 文字 ----

  /// 块上的标题。
  static const Color onHub = Color(0xFFFFFFFF);

  /// 块上的说明（86% 白：再淡对比度就不够了）。
  static const Color onHubSecondary = Color(0xDBFFFFFF);

  /// 背景上的标签（坞里的小字、没选中的页签）：64% 白。
  static const Color onHubMuted = Color(0xA3FFFFFF);

  // ---- 玻璃与胶囊 ----

  /// 块上的信息胶囊：黑 24% 的深色玻璃，白字对比度比块本身更高。
  static const Color chipFill = Color(0x3D000000);

  /// 顶带的状态胶囊底：白 10%。
  static const Color glassFill = Color(0x1AFFFFFF);

  /// 比 [glassFill] 亮一档的玻璃：白 18%。按下去的胶囊和卡片、进度条和环的底圈用它。
  /// （枢纽页的块、卡片、胶囊都没有描边，所以它只做填充。）
  static const Color glassStrong = Color(0x2EFFFFFF);

  /// 选中的玻璃胶囊（年级、筛选）：白 22%。
  static const Color selectedFill = Color(0x38FFFFFF);

  /// 一整块深色玻璃的底：深靛蓝 55%。图谱的节点区（后层）用它，没有描边。
  static const Color panelFill = Color(0x8C0B0E2E);

  /// 叠在画布上的前层面板的底：深靛蓝 94%，几乎不透——后面的节点透出来会和面板上的字打架。
  /// 图谱的详情面板用它，靠柔和的投影和后层分开（没有描边）。
  static const Color overlayFill = Color(0xF00B0E2E);

  /// 前层面板的投影：黑 45%。
  static const Color overlayShadow = Color(0x73000000);

  /// 按压时盖在块上的提亮：白 6%。
  static const Color pressedOverlay = Color(0x0FFFFFFF);

  /// 插图占位块：白 8% 的底、白 24% 的线（占位的虚框，素材放进去就没了，是唯一留着线的地方）。
  static const Color placeholderFill = Color(0x14FFFFFF);
  static const Color placeholderStroke = Color(0x3DFFFFFF);

  // ---- 行动胶囊（整屏唯一"响亮"的颜色） ----

  /// 亮绿 → 青的渐变，深色字（对比度 ≥ 8.5）。
  static const Color actionTop = Color(0xFF7BE495);
  static const Color actionBottom = Color(0xFF34D1B2);
  static const Color onAction = Color(0xFF06241C);
}

/// 功能块的色相：每个功能一个，坞里的图标方块和对应的块同色。
///
/// 都是低亮度的"宝石色"：白字落在浅端也有 ≥ 5.5:1 的对比度，说明文字（86% 白）≥ 4.5:1，
/// 夜里看一大块也不刺眼。颜色按功能固定，不按"好坏"着色（06 第 3.2 节的表）。
enum HubHue {
  /// 练习、下一步（品牌色）。
  blue(Color(0xFF2E59EF), Color(0xFF1F3BAA)),

  /// 学习（首页）、继续上次。
  indigo(Color(0xFF4B55D6), Color(0xFF2E34A0)),

  /// 知识图谱、挑战。
  violet(Color(0xFF6B4BE0), Color(0xFF4A2DAA)),

  /// 按章节练、我的。
  teal(Color(0xFF097378), Color(0xFF0A4E78)),

  /// 本周进步、已掌握。
  green(Color(0xFF117850), Color(0xFF0B5A3C)),

  /// 复习（"该复习了"）。
  amber(Color(0xFF9D5509), Color(0xFF7A3F06)),

  /// 错题（纠正语气，不是红色）。
  coral(Color(0xFFB54028), Color(0xFF8A2A16)),

  /// 试一试、家长模式。
  rose(Color(0xFFB6376D), Color(0xFF86224F));

  const HubHue(this.light, this.deep);

  /// 渐变的浅端（左上）：文字对比度按它算。
  final Color light;

  /// 渐变的深端（右下）。
  final Color deep;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [light, deep],
  );
}
