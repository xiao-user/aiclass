import 'package:flutter/widgets.dart';

import 'radii.dart';

/// 形状：圆角面一律是**超椭圆**（苹果那种连续曲率的圆角），不是普通的圆弧圆角。
///
/// 半径取自 [AppRadii]，数值不变（12、16、24、28），只是曲线从直边到弧顶是渐变的，大块的面看上去更柔和。
/// `BoxDecoration` 只能画圆弧圆角，所以圆角面一律用 [ShapeDecoration]（`shape: AppShapes.card`），
/// 按形状裁内容用 [ClipRSuperellipse]（`borderRadius: AppRadii.card`）；页面和组件里不写
/// `ClipRRect`、`RoundedRectangleBorder`、带 `borderRadius` 的 `BoxDecoration`
/// （`test/design_system/design_rules_test.dart` 检查）。
///
/// 胶囊（[StadiumBorder]，两端本来就是连续的半圆）和正圆（`CircleBorder`）保持原样。
/// 例外：forui 自己画、不接受自定义形状的浮层（菜单、提示气泡）仍是普通圆角（`design_system/forui/`）。
/// 见 docs/product/03-design-system.md 第 2.3 节。
abstract final class AppShapes {
  /// 硬封皮：装订侧薄锐，右侧两角连续圆滑。
  static const RoundedSuperellipseBorder book = RoundedSuperellipseBorder(
    borderRadius: AppRadii.book,
  );

  /// 页块是封皮轮廓的真实内缩，圆角半径与悬边同步减小。
  static Path bookPages(
    Rect rect, {
    required double inset,
    required double bindingWidth,
  }) => Path.combine(
    PathOperation.intersect,
    Path()
      ..addRSuperellipse(AppRadii.book.toRSuperellipse(rect).deflate(inset)),
    Path()..addRect(
      Rect.fromLTRB(
        rect.left + bindingWidth,
        rect.top,
        rect.right,
        rect.bottom,
      ),
    ),
  );

  /// 装订端盖沿用超椭圆，同时收圆纸块一侧的端角，不留下斜切口。
  static Path bookBinding(Rect rect, {required double width}) => book
      .copyWith(borderRadius: BorderRadius.all(AppRadii.book.bottomLeft))
      .getOuterPath(Rect.fromLTWH(rect.left, rect.top, width, rect.height));

  /// 缩略图、题目图。
  static const RoundedSuperellipseBorder image = RoundedSuperellipseBorder(
    borderRadius: AppRadii.image,
  );

  /// 文字按钮：本体、底边与焦点使用同一条连续曲率轮廓。
  static const RoundedSuperellipseBorder button = RoundedSuperellipseBorder(
    borderRadius: AppRadii.button,
  );

  /// 输入框、选项徽章、提示块、菜单、提示条。
  static const RoundedSuperellipseBorder control = RoundedSuperellipseBorder(
    borderRadius: AppRadii.control,
  );

  /// 卡片。
  static const RoundedSuperellipseBorder card = RoundedSuperellipseBorder(
    borderRadius: AppRadii.card,
  );

  /// 弹窗、首页主操作卡。
  static const RoundedSuperellipseBorder panel = RoundedSuperellipseBorder(
    borderRadius: AppRadii.panel,
  );

  /// 枢纽页的功能块。
  static const RoundedSuperellipseBorder hubBlock = RoundedSuperellipseBorder(
    borderRadius: AppRadii.hubBlock,
  );

  /// 底部面板：只有上边两个角是圆的。
  static const RoundedSuperellipseBorder sheet = RoundedSuperellipseBorder(
    borderRadius: AppRadii.sheet,
  );

  static const RoundedSuperellipseBorder tutorSheet = RoundedSuperellipseBorder(
    borderRadius: AppRadii.tutorSheet,
  );

  /// 标签、筛选块、进度条：完全的胶囊形。
  static const StadiumBorder pill = StadiumBorder();

  /// 自己带半径的超椭圆（四角不同的气泡、按图标尺寸定半径的方块……）。
  /// [side] 只给焦点环、选中指示环和内容本身的线（板书圈划、整页框）用，不拿来分隔层级
  /// （03 第 2.7 节）。
  static RoundedSuperellipseBorder of(
    BorderRadiusGeometry radius, {
    BorderSide side = BorderSide.none,
  }) => RoundedSuperellipseBorder(borderRadius: radius, side: side);

  /// [shape] 的圆角半径；胶囊和圆没有固定半径，取 [fallback]（给"按形状裁内容"、焦点框用）。
  static BorderRadiusGeometry radiusOf(
    ShapeBorder shape, {
    BorderRadiusGeometry fallback = AppRadii.control,
  }) => shape is RoundedSuperellipseBorder ? shape.borderRadius : fallback;

  static ShapeBorder withSide(ShapeBorder shape, BorderSide side) =>
      shape is OutlinedBorder ? shape.copyWith(side: side) : shape;
}
