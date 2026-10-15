import 'package:flutter/widgets.dart';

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
  static const homeNextStep = ArtSlot(
    'home/next-step',
    '摊开的练习册 + 铅笔，3D 质感，蓝紫色调',
    width: 520,
    height: 440,
  );
  static const homeCapture = ArtSlot(
    'home/capture',
    '手机取景框 + 一道题，青色调',
    width: 360,
    height: 360,
  );
  static const homeReview = ArtSlot(
    'home/review',
    '沙漏或闹钟，琥珀色调',
    width: 280,
    height: 280,
  );
  static const homeGraph = ArtSlot(
    'home/graph',
    '星轨 + 悬浮的六面体，紫色调',
    width: 440,
    height: 320,
  );
  static const homeMistakes = ArtSlot(
    'home/mistakes',
    '笔记本 + 书签，珊瑚色调',
    width: 280,
    height: 280,
  );
  static const homeWeekly = ArtSlot(
    'home/weekly',
    '奖杯或上升的柱子，绿色调',
    width: 280,
    height: 280,
  );
  static const homeResume = ArtSlot(
    'home/resume',
    '书签 / 继续播放',
    width: 220,
    height: 220,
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
  static const meSettings = ArtSlot(
    'me/settings',
    '齿轮',
    width: 280,
    height: 280,
  );
  static const meParent = ArtSlot(
    'me/parent',
    '盾牌或小房子',
    width: 280,
    height: 280,
  );
  static const backdropHub = ArtSlot(
    'backdrop/hub',
    '可选：整页的星空背景（现在用代码画的渐变 + 光斑）',
    width: 2732,
    height: 2048,
  );

  static const List<ArtSlot> all = [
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
    meProfile,
    meSettings,
    meParent,
    backdropHub,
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
