import 'package:flutter/painting.dart';

import 'palette.dart';

/// 用户指定保留的固定加载材质，不随全局 Radix Green / Mint 改色。
/// 识题等待的材质色：按参考图取青绿封面、白色透光页片和冷色弥散背景。
/// 仅设计系统绘制使用；页面使用 ThinkingBackground / FlippingBook / RotatingPages。
abstract final class ThinkingPalette {
  static const white = AppPalette.paperWhite;
  static const coverCyan = Color(0xFFAEF3F5);
  static const coverMint = Color(0xFF6CF7C3);
  static const coverLight = Color(0xFFB0FFD7);
  static const mistCyan = Color(0xFFB3F8F5);
  static const mistBlue = Color(0xFFDEF1FE);
  static const mistLavender = Color(0xFFEEE9FC);
}
