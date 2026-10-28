import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

/// 草稿纸工具行里的动作按钮（「识别」「当新题问」）：窗口放得下时是带字的 [AppButton]，
/// 放不下时只留图标的 [AppIconButton]（名字在 tooltip 里）。页面测试不关心是哪一种，按名字找。
Finder padAction(String label) => find.byWidgetPredicate(
  (widget) =>
      (widget is AppButton && widget.label == label) ||
      (widget is AppIconButton && widget.tooltip == label),
  description: '草稿纸里的「$label」',
);
