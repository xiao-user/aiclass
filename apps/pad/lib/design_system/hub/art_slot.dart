import 'package:flutter/widgets.dart';

import '../tokens.dart';

/// 一块插图的"预订单"：名字、画什么、多大。素材没到位时不展示、不占用布局空间；
/// 到位后把 [ready] 改成 true（并把 PNG 放进 `assets/art/<名字>.png`），页面不用改。
///
/// 清单和画法的要求见 docs/product/06-hub-style.md 第 7 节；`hub_test` 检查这里的每一项都在文档里。
@immutable
class ArtSlot {
  const ArtSlot(
    this.name,
    this.description, {
    required this.width,
    required this.height,
    this.ready = false,
  });

  /// 文件名（不含扩展名），例如：`home/next-step`。
  final String name;

  /// 画什么（给画师 / 生成素材的人看）。
  final String description;

  /// 建议的像素大小（@2x）。
  final int width;
  final int height;

  /// 素材文件已经放进 `assets/art/`。
  final bool ready;

  String get assetPath => 'assets/art/$name.png';
}

/// 全部插图位。**新增一个就在这里登记，再补进文档第 7 节的表。**
abstract final class ArtSlots {
  static const dialogCompanion = ArtSlot(
    'dialog-companion',
    '与现有学生头像同风格的白蓝学习助手，透明半身、双手搭在弹窗边缘',
    width: 1312,
    height: 1199,
    ready: true,
  );
  static const studentBoy = ArtSlot(
    'student/boy',
    '用户提供的男生头像原图',
    width: 176,
    height: 176,
    ready: true,
  );
  static const studentGirl = ArtSlot(
    'student/girl',
    '用户提供的女生头像原图',
    width: 176,
    height: 176,
    ready: true,
  );
  static const homeNextStep = ArtSlot(
    'home/next-step',
    '摊开的练习册 + 铅笔，3D 质感，蓝紫色调',
    width: 520,
    height: 440,
  );
  static const homeCapture = ArtSlot(
    'home/capture',
    '用户提供的手机取景场景原图',
    width: 1143,
    height: 705,
    ready: true,
  );
  static const homeReview = ArtSlot(
    'home/review',
    '用户提供的金色任务清单原图',
    width: 1078,
    height: 652,
    ready: true,
  );
  static const homeGraph = ArtSlot(
    'home/graph',
    '星轨 + 悬浮的六面体，紫色调',
    width: 440,
    height: 320,
  );
  static const homeMistakes = ArtSlot(
    'home/mistakes',
    '用户提供的紫色活页错题本原图',
    width: 1281,
    height: 691,
    ready: true,
  );
  static const homeWeekly = ArtSlot(
    'home/weekly',
    '奖杯或上升的柱子，绿色调',
    width: 280,
    height: 280,
  );
  static const homeResume = ArtSlot(
    'home/resume',
    '用户提供的平板与对话气泡原图',
    width: 1023,
    height: 683,
    ready: true,
  );
  static const homeTry = ArtSlot('home/try', '灯泡', width: 220, height: 220);
  static const practiceChallenge = ArtSlot(
    'practice/challenge',
    '山峰或火箭',
    width: 360,
    height: 360,
  );
  static const practiceChapters = ArtSlot(
    'practice/chapters',
    '一摞书',
    width: 360,
    height: 360,
  );
  static const mistakesCauses = ArtSlot(
    'mistakes/causes',
    '放大镜',
    width: 280,
    height: 280,
  );
  static const meProfile = ArtSlot(
    'me/profile',
    '头像框 / 星球',
    width: 360,
    height: 360,
  );
  static const mistakesReview = ArtSlot(
    'mistakes/review',
    '用户提供的绿色循环箭头与错题册原图',
    width: 1025,
    height: 635,
    ready: true,
  );
  static const meSettings = ArtSlot(
    'me/settings',
    '齿轮',
    width: 280,
    height: 280,
  );
  static const meParent = ArtSlot(
    'me/parent',
    '用户提供的亲子与盾牌原图',
    width: 1540,
    height: 696,
    ready: true,
  );
  static const backdropHub = ArtSlot(
    'backdrop/hub',
    '用户提供的蓝青灰弥散背景原图，五个枢纽页共用且固定',
    width: 1920,
    height: 1080,
    ready: true,
  );
  static const backdropExplainDesk = ArtSlot(
    'backdrop/explain-desk',
    '用户提供的暖色桌面背景原图，板书讲解页全屏背景',
    width: 1672,
    height: 941,
    ready: true,
  );
  static const explainPencil = ArtSlot(
    'explain-pencil',
    '板书讲解页指示当前书写行的黄色笔尖，透明底',
    width: 1263,
    height: 1246,
    ready: true,
  );

  static const mistakeDetailAssets = [
    ArtSlot(
      'mistakes/detail-imgContentFrame',
      'Figma 错题详情原始资源',
      width: 251,
      height: 252,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgEllipse368',
      'Figma 错题详情原始资源',
      width: 109,
      height: 490,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgEllipse369',
      'Figma 错题详情原始资源',
      width: 109,
      height: 490,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgEllipse983',
      'Figma 错题详情原始资源',
      width: 1486,
      height: 746,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgEllipse984',
      'Figma 错题详情原始资源',
      width: 2282,
      height: 744,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgEllipse985',
      'Figma 错题详情原始资源',
      width: 1492,
      height: 746,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgEllipse986',
      'Figma 错题详情原始资源',
      width: 1626,
      height: 746,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgGroup',
      'Figma 错题详情原始资源',
      width: 107,
      height: 81,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconArrowTriangleRight',
      'Figma 错题详情原始资源',
      width: 36,
      height: 36,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconCamera1',
      'Figma 错题详情原始资源',
      width: 48,
      height: 48,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconChevronLeftMedium',
      'Figma 错题详情原始资源',
      width: 72,
      height: 72,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconChevronLeftMedium1',
      'Figma 错题详情原始资源',
      width: 72,
      height: 72,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconCrossMedium',
      'Figma 错题详情原始资源',
      width: 72,
      height: 72,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconEye',
      'Figma 错题详情原始资源',
      width: 72,
      height: 72,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgIconWriting',
      'Figma 错题详情原始资源',
      width: 48,
      height: 48,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgLine273',
      'Figma 错题详情原始资源',
      width: 2142,
      height: 3,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgLine4',
      'Figma 错题详情原始资源',
      width: 624,
      height: 3,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgStar8',
      'Figma 错题详情原始资源',
      width: 151,
      height: 151,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgStar9',
      'Figma 错题详情原始资源',
      width: 67,
      height: 67,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-imgSubtract',
      'Figma 错题详情原始资源',
      width: 354,
      height: 562,
      ready: true,
    ),
    ArtSlot(
      'mistakes/detail-teacher',
      'Figma 错题详情原始资源',
      width: 1155,
      height: 1362,
      ready: true,
    ),
  ];

  static const List<ArtSlot> all = [
    dialogCompanion,
    ...mistakeDetailAssets,
    studentBoy,
    studentGirl,
    homeNextStep,
    homeCapture,
    homeReview,
    homeGraph,
    homeMistakes,
    homeWeekly,
    homeResume,
    homeTry,
    practiceChallenge,
    practiceChapters,
    mistakesCauses,
    mistakesReview,
    meProfile,
    meSettings,
    meParent,
    backdropHub,
    backdropExplainDesk,
    explainPencil,
  ];
}

/// 插图素材：仅展示已就绪的图片；未就绪时不显示任何占位内容。
/// 装饰性图片不参与读屏。父级可通过 [available] 决定是否分配空间。
class AssetSlot extends StatelessWidget {
  const AssetSlot(
    this.slot, {
    super.key,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.center,
  });

  final ArtSlot slot;
  final BoxFit fit;
  final AlignmentGeometry alignment;

  static bool available(Widget? art) =>
      art != null && (art is! AssetSlot || art.slot.ready);

  @override
  Widget build(BuildContext context) {
    if (slot.ready) {
      return ExcludeSemantics(
        child: Image.asset(slot.assetPath, fit: fit, alignment: alignment),
      );
    }
    return const SizedBox.shrink();
  }
}

/// 原图上的主题色仅从底部过渡到中部，上半部透明，不拦截点击。
class HubArtBackdrop extends StatelessWidget {
  const HubArtBackdrop({super.key, required this.slot});

  final ArtSlot slot;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      fit: StackFit.expand,
      children: [
        AssetSlot(slot, fit: BoxFit.cover, alignment: Alignment.topCenter),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.center,
              colors: [HubPalette.artTintBottom, HubPalette.artTintTop],
            ),
          ),
        ),
      ],
    ),
  );
}
