import 'package:flutter/widgets.dart';

/// 间距：以 4 dp 为基本格，所有值都是 4 的倍数。
/// 各档的用途见 docs/product/03-design-system.md 第 2.4 节。
abstract final class AppSpacing {
  /// 图标和文字的间隙；标签内上下边距。
  static const double xs = 4;

  /// 相邻可点元素的最小间距；换行标签的间距。
  static const double s = 8;

  /// 卡片内元素之间；弹窗按钮之间；列表项之间。
  static const double m = 12;

  /// 卡片内边距；窄窗页边距；卡片与卡片之间。
  static const double l = 16;

  /// 弹窗内边距；分区之间；中等窗口页边距。
  static const double xl = 24;

  /// 宽窗页边距；大分区之间。
  static const double xxl = 32;

  /// 空状态、欢迎页的上下留白。
  static const double xxxl = 48;
}

/// 常用的内边距组合。
abstract final class AppInsets {
  /// 卡片。
  static const EdgeInsets card = EdgeInsets.all(AppSpacing.l);

  /// 主要信息卡、空状态。
  static const EdgeInsets cardRoomy = EdgeInsets.all(AppSpacing.xl);

  /// 弹窗。
  static const EdgeInsets dialog = EdgeInsets.all(AppSpacing.xl);

  /// 小标签。
  static const EdgeInsets tag = EdgeInsets.symmetric(
    horizontal: AppSpacing.m,
    vertical: AppSpacing.xs,
  );

  /// 页面底部操作栏（`bottomNavigationBar` 里）。
  static const EdgeInsets actionBar = EdgeInsets.fromLTRB(
    AppSpacing.xl,
    AppSpacing.s,
    AppSpacing.xl,
    AppSpacing.l,
  );

  /// 页面底部固定面板（讲题输入区、讲题结束卡）。
  static const EdgeInsets bottomPanel = EdgeInsets.symmetric(
    horizontal: AppSpacing.l,
    vertical: AppSpacing.m,
  );

  /// 提示块（`AppCallout`）。
  static const EdgeInsets callout = EdgeInsets.all(AppSpacing.m);

  /// 横幅（`AppCallout.banner`）。
  static const EdgeInsets banner = EdgeInsets.symmetric(
    horizontal: AppSpacing.l,
    vertical: AppSpacing.s,
  );
}
