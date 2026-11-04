import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

/// 共用手写托盘里的动作按钮，按提示名称查找。
Finder padAction(String label) => find.byWidgetPredicate(
  (widget) =>
      (widget is AppButton && widget.label == label) ||
      (widget is AppIconButton && widget.tooltip == label) ||
      (widget is AppTrayButton && widget.tooltip == label),
  description: '草稿纸里的「$label」',
);
