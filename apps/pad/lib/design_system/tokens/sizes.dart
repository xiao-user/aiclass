import 'package:flutter/widgets.dart';

/// 尺寸。Pad 阅读距离远，触控尺寸比手机规范大一档，见 docs/product/02-pad-experience.md。
/// 各项的用途见 docs/product/03-design-system.md 第 2.5 节。
abstract final class AppSizes {
  static const double conversationSidebarWidth = 280;

  /// 圈选问 AI 的局部缩略图。
  static const double circlePreview = 72;
  static const double circleThinkingWidth = 360;
  static const double circleThinkingHeight = 64;
  static const double circlePanelWidth = 520;
  static const double circlePanelHeight = 720;

  /// 任何可点元素的最小触控区域。
  static const double minTouchTarget = 48;

  /// 按钮高度：L / M（默认）/ S；所有外观与图标按钮共用，触控区域至少 48。
  static const double buttonLarge = 56;
  static const double buttonMedium = 48;
  static const double buttonSmall = 40;
  static const double buttonMinWidth = 64;

  /// 章节导航的最大宽度，包含文字时随字号缩放。
  static const double graphChapterNavigationWidth = 300;

  static const double chipHeight = 40;

  /// 悬浮图标按钮的大号尺寸，沿用 L。
  static const double fabLarge = buttonLarge;

  /// 护眼休息的倒计时圆环。
  static const double countdownRing = 120;

  /// 翻页的书（等 AI 时的加载动画 `FlippingBook`）的画面宽；书连单层封面占其中的 83%，
  /// 上面留出翻起来的页子的高度。
  static const double loadingBook = 208;

  /// 绕轴从右向左旋转的构思页片（`RotatingPages`）的画面宽。
  static const double loadingPages = 280;

  /// 讲题过程页的主视觉（`BookGlow`，书页里的光）：常规 / 紧凑窗口的画面宽。
  static const double preparingBook = 190;
  static const double preparingBookCompact = 148;

  static const double shutterButton = 72;
  static const double pinKey = 76;
  static const double pinDot = 16;
  static const double avatar = 56;

  /// 步骤列表里的序号圆点，与一行正文等高。
  static const double stepBadge = 28;

  /// 线宽：普通描边 / 选中态描边。
  static const double borderThin = 1;
  static const double borderStrong = 2;

  static const double progressBarHeight = 8;

  /// 有分量的按压：按钮、选项块底部那条"底边"的厚度。
  static const double pressDepth = 4;

  /// 选项块里的字母徽章。
  static const double optionBadge = 32;

  /// 一排等宽的选项块里，每块至少这么宽；放不下就换行（讲题输入区）。
  static const double optionTileMinWidth = 150;

  /// Figma 带练输入与作答模块。
  static const double tutorQuickActionHeight = buttonMedium;
  static const double tutorComposerActionWidth = buttonMedium;
  static const double tutorOptionHeight = 64;
  static const double tutorOptionDepth = 6;
  static const double tutorGlowCanvasWidth = 1280;
  static const double tutorSurfaceShadowBlur = 24;

  /// 页面里只有一个主按钮、居中摆放时的最大宽度（引导的欢迎页和完成页）。
  static const double primaryActionMaxWidth = 360;

  /// 底部反馈条左边的图标圆。
  static const double feedbackIcon = 40;

  /// 掌握度环（结果页、知识点页）；卡片上的小环用 [masteryRingSmall]。
  static const double masteryRing = 96;
  static const double masteryRingSmall = 56;
  static const double masteryRingTiny = 36;

  /// 最近几次对错的小圆点。
  static const double recentDot = 12;

  /// 填空答案保持可读的行长，窄窗口自然收缩。
  static const double practiceAnswerWidth = 480;
  static const double practiceCheckWidth = 320;
  static const double practiceStageWidth = 1040;
  static const double practiceQuestionMinHeight = 248;
  static const double practiceQuestionCompactHeight = 144;
  static const double practiceOptionHeight = 80;
  static const double practiceOptionBadge = 40;
  static const double practiceHeaderWidth = 720;
  static const double practiceResultItemWidth = 40;

  /// 板书讲解的两栏最小阅读宽度（包含各自内边距），随字号调整断点。
  /// 参考图双页布局：左题 45%、右解析 55%，按实际窗口与字号决定重排。
  static const int explainQuestionFlex = 45;
  static const int explainAnalysisFlex = 55;
  static const double explainSpreadMinWidth = 760;
  static const double explainFullSpeedLabelWidth = 380;
  static const double explainQuestionStackHeight = 176;
  static const double explainQuestionStackShare = 0.3;

  /// 底部字幕区里那句话最多占纸面高度的比例：窄窗、特大字号时一句话折成很多行，
  /// 超出的部分在字幕区里滚动，给解题步骤留出位置（explain.md「页面」）。
  static const double explainCaptionMaxShare = 0.15;

  /// 透明笔尖资源包含留白；以参考图的可见笔身大小呈现，不撑高公式行。
  static const double explainPencilWidth = 72;
  static const double explainPencilHeight = 80;
  static const double explainBoardMinWidth = 480;
  static const double explainCompanionMinWidth = 320;
  static const double explainCompanionShare = 0.34;
  static const double explainCompanionMaxHeightShare = 0.45;

  /// 窄窗中主操作换成上下两排，给正文和稳定操作区留足高度。
  static const double explainCompactCompanionMaxHeightShare = 0.6;
  static const double explainHelpShare = 0.6;

  /// 求助面板的标题、输入控件和最小阅读空间；键盘挤压后优先展开面板。
  static const double explainHelpMinHeight = 320;
  static const double explainActionsMinWidth = 360;

  /// 内容区左下角有悬浮的草稿纸按钮（高 56 + 离下边的页边距）：它下面的长列表、对话、题目卡
  /// 的底部要留出这么多空（替换原来的底部内边距），免得最后一行被盖住。
  static const double fabClearance = 96;

  /// 手写工具托盘（`AppToolTray`，草稿纸与手写提问共用）：浮条的高；它加上离弹层下边的 8 dp，
  /// 正好落在 [fabClearance] 给草稿纸按钮留的位置里。
  static const double toolTrayHeight = 72;

  /// 托盘里没选中的工具探出浮条多少（工具图的上半截）；选中的再多出 [toolTrayRaise]。
  static const double toolTrayPeek = 46;
  static const double toolTrayRaise = 12;

  /// 每件工具的触控宽度（高是整条浮条）。
  static const double toolTrayToolWidth = 56;

  /// 托盘里圆形图标按钮的默认 M 直径。
  static const double toolTrayButton = buttonMedium;

  /// 共用弥散背景最大解码宽度，避免大屏上无意义放大解码。
  static const int hubBackdropDecodeMax = 1920;

  /// 知识图谱：横屏时右边详情面板的宽度。
  static const double graphPanelWidth = 320;

  /// 星空仅用于装饰，不参与节点布局与热区。
  static const double graphStarArea = 1800;
  static const int graphStarLimit = 560;
  static const double graphStarSmall = .35;
  static const double graphStarMedium = .8;
  static const double graphStarLarge = 1.2;
  static const double graphStarHalo = 3.5;
  static const double graphStarDrift = 6;
  static const double graphStarDriftNear = 12;

  /// 球体与外晕，技能节点整体热区由布局另行保留。
  static const double graphOrb = 48;
  static const double graphOrbHalo = 8;

  static const double graphOrbSelectedScale = 1.28;
  static const double graphOrbHighlightedScale = 1.05;
  static const double graphLinkWidth = 1;
  static const double graphLinkFadedWidth = .8;
  static const double graphLinkDownstreamWidth = 1.1;
  static const double graphLinkSelectedWidth = 1.7;
  static const double graphLinkChainWidth = 2;
  static const double graphArrowSize = 4.5;
  static const double graphArrowWidth = .9;
  static const double graphArrowGap = 2;
  static const double graphFlowSpeed = 180;
  static const double graphFlowTrail = 34;
  static const double graphFlowCoreWidth = 1.3;
  static const double graphFlowGlowWidth = 4;

  /// 知识图谱地图：平移时四周能拖出多少空白。
  static const double graphPanMargin = 120;

  /// 全目录地图的节点多于这个数才做视口裁剪和语义缩放（局部图不到 25 个，不裁剪）。
  static const int graphCullAbove = 48;

  /// 语义缩放：缩放低于它只画章区和列标题，不画节点和连线；放大到 [graphSemanticZoomBack]
  /// 以上才画回来（两个值错开，缩放停在门槛上不会闪）。
  static const double graphSemanticZoom = 0.45;
  static const double graphSemanticZoomBack = 0.5;

  /// 一组练习的结果页，横屏时左边成绩和按钮那一列的宽度。
  static const double practiceResultSideWidth = 340;

  /// 结果页顶部的大环。
  static const double masteryRingLarge = 136;

  /// 内容最大宽度：仪表盘类 / 报告类 / 表单与设置。
  static const double contentMaxWidth = 1200;
  static const double mistakeContentWidth = 1080;
  static const double mistakeCardMinWidth = 280;
  static const double mistakeCardHeight = 300;
  static const double hubShortcutMinHeight = 72;
  static const double contentMedium = 960;
  static const double contentNarrow = 720;

  /// 弹窗宽度：确认类 / 表单类。
  static const double dialogNarrow = 480;
  static const double dialogWide = 640;

  static const double toastMaxWidth = 560;

  /// 枢纽页（docs/product/06-hub-style.md 第 3.1 节）：顶带高度（不含安全区）、坞的高度
  /// （图标方块 + 间隙 + 一行小字，没有外层长条；字号放大时随字号长高）。
  static const double hubTopBarHeight = 72;
  static const double hubDockHeight = 76;

  /// 坞里的图标方块（选中的满尺寸；其余缩到 86%）；compact 窗口里用小一档的。
  static const double hubDockTile = 52;
  static const double hubDockTileCompact = 44;

  /// 宽窗里坞的最大宽度，五项均分。
  static const double hubDockMaxWidth = 520;

  /// 窗口高度到这个值就是"宽松"的留白档（`HubInsets`：上下各 32）；更矮的窗口各 24。
  static const double hubRoomyHeight = 760;

  /// 功能块、主推块的最小高度：舞台放不下时才滚动，块保持这个高度。里面是文字，用的时候乘字号缩放。
  static const double hubBlockMinHeight = 184;

  /// 分类与最近题目组成的完整信息面板。
  static const double hubSummaryMinHeight = 416;
  static const double hubHeroMinHeight = 264;

  /// 横屏马赛克里，右边的小块要放下一整排（每块 [hubCellMinWidth]）时，主推块最窄能让到多宽。
  static const double hubHeroMinWidth = 340;

  /// 等大的块网格（章节）和横屏马赛克右边的小块，每块至少这么宽（不随字号放大）。
  static const double hubCellMinWidth = 168;

  /// 章节标题可用两行，矮横屏允许六列，避免挤压顶部安全区。
  static const double hubChapterMinWidth = 160;

  /// 等大的块网格（章节）每块至少这么高（用的时候乘字号缩放）：章节块里只有环、状态胶囊和章名，
  /// 没有可点的胶囊，比功能块（[hubBlockMinHeight]）矮一档：内边距 32 + 环 56 + 两行章名 56。
  static const double hubCellMinHeight = 144;

  /// 信息胶囊的视觉高度（触控区域补足到 [minTouchTarget]）、行动胶囊的高度。
  static const double hubPillHeight = 32;
  static const double hubActionHeight = 48;

  /// 色块内操作与主行动的最小宽度；使用时随字号缩放。
  static const double hubActionMinWidth = 112;

  /// 文字页签下面的指示线。
  static const double hubTabIndicatorWidth = 28;
  static const double hubTabIndicatorHeight = 4;

  /// 题目配图（几何图、函数图）的显示高度范围：小图放大到不小于最小高度（图上的字母才看得清），
  /// 大图缩小到不超过最大高度。里面有字母和数字，尺寸要随字号缩放（`context.scaled`）。
  static const double figureMinHeight = 140;
  static const double figureMaxHeight = 240;

  /// 题干里数据表每一列至少多宽：列数 × 这个宽度超过卡片宽度时，表格改为横向滑动。
  /// 里面是文字和公式，尺寸要随字号缩放（`context.scaled`）。
  static const double tableColumnMinWidth = 56;

  /// 讲题对话里 AI 卡片、学生气泡的最大宽度。
  static const double tutorDockMaxShare = 0.7;
  static const double tutorDockDefaultShare = 0.4;
  static const double tutorDockHandleWidth = 40;
  static const double tutorDockHandleHeight = 4;
  static const double aiCardMaxWidth = 760;
  static const double studentBubbleMaxWidth = 520;

  /// 全屏 AI 过程页（`AiProcessPage`）上下排时：内容居中，最宽这么多，窄窗撑满。
  static const double preparingMaxWidth = 640;

  /// 全屏 AI 过程页左右排（窗口宽 ≥ 840）时整体最宽这么多。
  static const double processMaxWidth = 1120;

  /// 课堂模式：扫码取景框的边长、抢答按钮的最大宽度（docs/product/features/classroom.md）。
  static const double classroomScanner = 360;
  static const double classroomBuzzButton = 240;
}

/// 图标尺寸：标签内 / 标签页与选项 / 默认 / 图标按钮与大图标 / 弹窗 / 空状态 / 欢迎页。
abstract final class AppIconSizes {
  static const double xs = 16;
  static const double s = 20;
  static const double m = 24;
  static const double l = 32;
  static const double xl = 48;
  static const double xxl = 64;
  static const double hero = 96;
}

extension AppScaledSize on BuildContext {
  /// 随系统字号缩放的尺寸。
  ///
  /// 卡片、图表里那些"按文字量定下来的固定尺寸"用它：字号放大到 130% 时，
  /// 文字和公式变大了，容器不跟着变大就会把内容挤出去（App 内"字号"设置同理）。
  double scaled(double size) => MediaQuery.textScalerOf(this).scale(size);
}
