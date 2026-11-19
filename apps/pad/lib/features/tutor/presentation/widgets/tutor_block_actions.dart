import 'package:flutter/widgets.dart';

import '../../domain/tutor_block.dart';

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
