import 'dart:async';
import 'dart:math';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';

/// 抢答（D 的 US-16）：先"准备…"，到点亮起大按钮"抢！"，按过就只等结果。不计分。
///
/// 亮起的时刻按本机单调时钟算（中枢给的是"多少毫秒后亮"），各平板差不到一帧，网络慢的不吃亏。
class ClassroomBuzzPanel extends StatefulWidget {
  const ClassroomBuzzPanel({
    super.key,
    required this.buzz,
    required this.nowMs,
    required this.onPress,
  });

  final cp.BuzzState buzz;

  /// 本机单调时钟（和 [cp.BuzzState.armAtMs] 同一个时钟）。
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
