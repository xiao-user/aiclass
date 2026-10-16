import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

/// 对话区里的思考行：AI 这一轮正在做什么。内容是真实的 Harness 运行活动，不含模型的草稿和答案。
///
/// 只有一行：左边星光、右边当前这一步；换到下一步时新的一句逐字显示，进行中的文字有一道光扫过
/// （[AiStatusLine]）。完整的过程记录只在开场的全屏过程页（`TutorPreparingView`）里看。
class TutorThinkingTrace extends StatelessWidget {
  const TutorThinkingTrace({
    super.key,
    required this.activities,
    required this.responding,
    this.interrupted = false,
  });

  final List<TutorActivity> activities;
  final bool responding;
  final bool interrupted;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final current = responding
        ? activities.where((item) => item.state == 'running').lastOrNull
        : null;
    final label = current != null
        ? l10n.activityLabel(current)
        : responding
        ? l10n.tutorThinking
        : interrupted
        ? l10n.tutorThinkingStopped
        : l10n.tutorThinkingDone;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: AiStatusLine(label: label, running: responding),
    );
  }
}
