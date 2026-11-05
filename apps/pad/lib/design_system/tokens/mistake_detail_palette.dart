import 'package:flutter/painting.dart';

/// 用户指定 Figma 8321:2010 / 8328:5813 的固定浅色页面。
/// 仅供错题详情使用，不参与全局 Radix 主题或其他页面的语义映射。
abstract final class AppMistakePalette {
  static const sky = Color(0xFF8BD8FF);
  static const skyBottom = Color(0xFFECF9FF);
  static const paper = Color(0xFFF6F7F9);
  static const ink = Color(0xFF575859);
  static const secondary = Color(0xFF898A8C);
  static const blue = Color(0xFF1B72F5);
  static const selected = Color(0xFFE8F5FF);
  static const orange = Color(0xFFFF9C00);
  static const orangeEnd = Color(0xFFFF6B0F);
  static const answerFrom = Color(0xFFEDF4FF);
  static const answerTo = Color(0xFFE4EFFF);
}
