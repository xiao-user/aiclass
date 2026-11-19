import 'package:flutter/widgets.dart';

abstract final class AppSizes {
  static const double conversationSidebarWidth = 280;

  static const double circlePreview = 72;
  static const double circleThinkingWidth = 360;
  static const double circleThinkingHeight = 64;
  static const double circlePanelWidth = 520;
  static const double circlePanelHeight = 720;

  static const double minTouchTarget = 48;

  static const double buttonLarge = 56;
  static const double buttonMedium = 48;
  static const double buttonSmall = 40;
  static const double buttonMinWidth = 64;

  static const double graphChapterNavigationWidth = 300;

  static const double chipHeight = 40;

  static const double fabLarge = buttonLarge;

  static const double countdownRing = 120;

  static const double loadingBook = 208;

  static const double loadingPages = 280;

  static const double preparingBook = 190;
  static const double preparingBookCompact = 148;

  static const double shutterButton = 72;
  static const double pinKey = 76;
  static const double pinDot = 16;
  static const double avatar = 56;

  static const double stepBadge = 28;

  static const double borderThin = 1;
  static const double borderStrong = 2;

  static const double progressBarHeight = 8;

  static const double pressDepth = 4;

  static const double optionBadge = 32;

  static const double optionTileMinWidth = 150;

  static const double tutorQuickActionHeight = buttonMedium;
  static const double tutorComposerActionWidth = buttonMedium;
  static const double tutorOptionHeight = 64;
  static const double tutorOptionDepth = 6;
  static const double tutorGlowCanvasWidth = 1280;
  static const double tutorSurfaceShadowBlur = 24;

  static const double primaryActionMaxWidth = 360;

  static const double feedbackIcon = 40;

  static const double masteryRing = 96;
  static const double masteryRingSmall = 56;
  static const double masteryRingTiny = 36;

  static const double recentDot = 12;

  static const double practiceAnswerWidth = 480;
  static const double practiceCheckWidth = 320;
  static const double practiceStageWidth = 1040;
  static const double practiceQuestionMinHeight = 248;
  static const double practiceQuestionCompactHeight = 144;
  static const double practiceOptionHeight = 80;
  static const double practiceOptionBadge = 40;
  static const double practiceHeaderWidth = 720;
  static const double practiceResultItemWidth = 40;

  static const int explainQuestionFlex = 45;
  static const int explainAnalysisFlex = 55;
  static const double explainSpreadMinWidth = 760;
  static const double explainFullSpeedLabelWidth = 380;
  static const double explainQuestionStackHeight = 176;
  static const double explainQuestionStackShare = 0.3;

  static const double explainCaptionMaxShare = 0.15;

  static const double explainPencilWidth = 72;
  static const double explainPencilHeight = 80;
  static const double explainBoardMinWidth = 480;
  static const double explainCompanionMinWidth = 320;
  static const double explainCompanionShare = 0.34;
  static const double explainCompanionMaxHeightShare = 0.45;

  static const double explainCompactCompanionMaxHeightShare = 0.6;
  static const double explainHelpShare = 0.6;

  static const double explainHelpMinHeight = 320;
  static const double explainActionsMinWidth = 360;

  static const double fabClearance = 96;

  static const double toolTrayHeight = 72;

  static const double toolTrayPeek = 46;
  static const double toolTrayRaise = 12;

  static const double toolTrayToolWidth = 56;

  static const double toolTrayButton = buttonMedium;

  static const int hubBackdropDecodeMax = 1920;

  static const double graphPanelWidth = 320;

  static const double graphStarArea = 1800;
  static const int graphStarLimit = 560;
  static const double graphStarSmall = .35;
  static const double graphStarMedium = .8;
  static const double graphStarLarge = 1.2;
  static const double graphStarHalo = 3.5;
  static const double graphStarDrift = 6;
  static const double graphStarDriftNear = 12;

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

  static const double graphPanMargin = 120;

  static const int graphCullAbove = 48;

  static const double graphSemanticZoom = 0.45;
  static const double graphSemanticZoomBack = 0.5;

  static const double practiceResultSideWidth = 340;

  static const double masteryRingLarge = 136;

  static const double contentMaxWidth = 1200;
  static const double mistakeContentWidth = 1080;
  static const double mistakeCardMinWidth = 280;
  static const double mistakeCardHeight = 300;
  static const double hubShortcutMinHeight = 72;
  static const double contentMedium = 960;
  static const double contentNarrow = 720;

  static const double dialogNarrow = 480;
  static const double dialogWide = 640;

  static const double toastMaxWidth = 560;

  static const double hubTopBarHeight = 72;
  static const double hubDockHeight = 76;

  static const double hubDockTile = 52;
  static const double hubDockTileCompact = 44;

  static const double hubDockMaxWidth = 520;

  static const double hubRoomyHeight = 760;

  static const double hubBlockMinHeight = 184;

  static const double hubSummaryMinHeight = 416;
  static const double hubHeroMinHeight = 264;

  static const double hubHeroMinWidth = 340;

  static const double hubCellMinWidth = 168;

  static const double hubChapterMinWidth = 160;

  static const double hubCellMinHeight = 144;

  static const double hubPillHeight = 32;
  static const double hubActionHeight = 48;

  static const double hubActionMinWidth = 112;

  static const double hubTabIndicatorWidth = 28;
  static const double hubTabIndicatorHeight = 4;

  static const double figureMinHeight = 140;
  static const double figureMaxHeight = 240;

  static const double tableColumnMinWidth = 56;

  static const double tutorDockMaxShare = 0.7;
  static const double tutorDockDefaultShare = 0.4;
  static const double tutorDockHandleWidth = 40;
  static const double tutorDockHandleHeight = 4;
  static const double aiCardMaxWidth = 760;
  static const double studentBubbleMaxWidth = 520;

  static const double preparingMaxWidth = 640;

  static const double processMaxWidth = 1120;

  static const double classroomScanner = 360;
  static const double classroomBuzzButton = 240;
}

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
  double scaled(double size) => MediaQuery.textScalerOf(this).scale(size);
}
