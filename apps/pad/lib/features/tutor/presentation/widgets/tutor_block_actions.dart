import 'package:flutter/widgets.dart';

import '../../domain/tutor_block.dart';

/// 内容块上的动作交给页面处理：「下一步」卡片的按钮去练习、错题本、讲题或拍题。
///
/// 讲题功能不依赖练习、错题本：答疑页在对话区外面包一层，把动作接到对应的功能上；
/// 没有包这一层的页面里，卡片只显示说明，没有按钮。
class TutorBlockActions extends InheritedWidget {
  const TutorBlockActions({
    super.key,
    required this.onNextStep,
    required super.child,
  });

  final void Function(NextStepBlock block) onNextStep;

  static TutorBlockActions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TutorBlockActions>();

  @override
  bool updateShouldNotify(TutorBlockActions oldWidget) =>
      oldWidget.onNextStep != onNextStep;
}
