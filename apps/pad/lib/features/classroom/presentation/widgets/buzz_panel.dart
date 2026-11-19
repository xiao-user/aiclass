import 'dart:async';
import 'dart:math';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';

class ClassroomBuzzPanel extends StatefulWidget {
  const ClassroomBuzzPanel({
    super.key,
    required this.buzz,
    required this.nowMs,
    required this.onPress,
  });

  final cp.BuzzState buzz;

  final int Function() nowMs;
  final VoidCallback onPress;

  @override
  State<ClassroomBuzzPanel> createState() => _ClassroomBuzzPanelState();
}

class _ClassroomBuzzPanelState extends State<ClassroomBuzzPanel> {
  Timer? _arm;
  String? _pressed;

  @override
  void initState() {
    super.initState();
    _scheduleArm();
  }

  @override
  void didUpdateWidget(ClassroomBuzzPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.buzz.buzzId != widget.buzz.buzzId) _scheduleArm();
  }

  void _scheduleArm() {
    _arm?.cancel();
    final wait = widget.buzz.armAtMs - widget.nowMs();
    if (wait > 0) {
      _arm = Timer(Duration(milliseconds: max(wait, 1)), () => setState(() {}));
    }
  }

  @override
  void dispose() {
    _arm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final buzz = widget.buzz;
    if (!buzz.eligible) {
      return EmptyView(
        icon: AppIcons.rest,
        title: l10n.classroomBuzzSkip,
        tone: AppTone.neutral,
      );
    }
    final armed = buzz.armed(widget.nowMs());
    final pressed = _pressed == buzz.buzzId;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppSizes.classroomBuzzButton,
        ),
        child: AppButton.primary(
          size: AppButtonSize.large,
          expand: true,
          label: pressed
              ? l10n.classroomBuzzPressed
              : armed
              ? l10n.classroomBuzzGo
              : l10n.classroomBuzzWait,
          onPressed: armed && !pressed
              ? () {
                  setState(() => _pressed = buzz.buzzId);
                  widget.onPress();
                }
              : null,
        ),
      ),
    );
  }
}
