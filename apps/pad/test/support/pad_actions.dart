import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter_test/flutter_test.dart';

Finder padAction(String label) => find.byWidgetPredicate(
  (widget) =>
      (widget is AppButton && widget.label == label) ||
      (widget is AppIconButton && widget.tooltip == label) ||
      (widget is AppTrayButton && widget.tooltip == label),
  description: '草稿纸里的「$label」',
);
