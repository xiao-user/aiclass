import 'package:flutter/widgets.dart';

/// 圆角。内层圆角不大于外层；同一层级的同类元素圆角必须相同。
/// 各档的用途见 docs/product/03-design-system.md 第 2.3 节。
abstract final class AppRadii {
  /// 对话气泡的"尾巴"角。
  static const double xs = 4;

  /// 缩略图、题目图。
  static const double s = 8;

  /// 输入框、选项徽章、提示块、菜单、提示条。
  static const double m = 12;

  /// 卡片。
  static const double l = 16;

  /// 弹窗、底部面板、首页主操作卡。
  static const double xl = 24;

  /// 枢纽页的功能块（深色枢纽页专用）。里面的胶囊、图标底不大于它。
  static const double hub = 28;

  /// 所有文字按钮使用独立的 16 dp 超椭圆。
  static const BorderRadius button = BorderRadius.all(Radius.circular(l));

  static const BorderRadius book = BorderRadius.only(
    topLeft: Radius.circular(2),
    bottomLeft: Radius.circular(2),
    topRight: Radius.circular(m),
    bottomRight: Radius.circular(m),
  );

  static const BorderRadius image = BorderRadius.all(Radius.circular(s));
  static const BorderRadius control = BorderRadius.all(Radius.circular(m));
  static const BorderRadius card = BorderRadius.all(Radius.circular(l));
  static const BorderRadius panel = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius hubBlock = BorderRadius.all(Radius.circular(hub));

  /// 标签、筛选块、进度条：完全的胶囊形。
  static const BorderRadius pill = BorderRadius.all(Radius.circular(999));

  /// 底部面板：只有上边两个角是圆的。
  static const BorderRadius sheet = BorderRadius.vertical(
    top: Radius.circular(xl),
  );

  static const BorderRadius tutorSheet = BorderRadius.vertical(
    top: Radius.circular(32),
  );

  /// 学生的对话气泡：三个大圆角，右下角是小"尾巴"角。
  static const BorderRadius studentBubble = BorderRadius.only(
    topLeft: Radius.circular(l),
    topRight: Radius.circular(l),
    bottomLeft: Radius.circular(l),
    bottomRight: Radius.circular(xs),
  );
}
