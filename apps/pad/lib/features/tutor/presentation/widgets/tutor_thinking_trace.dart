import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_labels.dart';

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
