import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_protocol.dart';

/// Actual Harness activity history; it contains no model scratchpad or answers.
class TutorThinkingTrace extends StatefulWidget {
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
  State<TutorThinkingTrace> createState() => _TutorThinkingTraceState();
}

class _TutorThinkingTraceState extends State<TutorThinkingTrace> {
  bool _expanded = false;
  String _label(TutorActivity item) {
    final l = context.l10n;
    if (item.summary?.isNotEmpty ?? false) return item.summary!;
    if (item.operation == 'validation') return l.tutorActivityValidation;
    if (item.operation == 'tool') return l.tutorActivityTool;
    if (item.operation == 'prepare' && item.skill == 'tutor.local') {
      return l.tutorActivityLocal;
    }
    return switch (item.skill) {
      'tutor.plan' => l.tutorActivityPrepare,
      'tutor.solve' => l.tutorActivitySolve,
      'tutor.judge' => l.tutorActivityJudge,
      'tutor.decide' => l.tutorActivityDecide,
      'tutor.review_question' => l.tutorActivityReview,
      'tutor.respond' || 'tutor.explain' => l.tutorActivityRespond,
      _ => l.tutorActivityGeneric,
    };
  }

  @override
  Widget build(BuildContext context) {
    final running =
        widget.responding && widget.activities.any((a) => a.state == 'running');
    final current =
        widget.activities.where((a) => a.state == 'running').lastOrNull ??
        widget.activities.last;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (running)
                const AppSpinner(size: AppIconSizes.s)
              else
                Icon(
                  AppIcons.check,
                  size: AppIconSizes.s,
                  color: context.colors.onSurfaceVariant,
                ),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  running
                      ? _label(current)
                      : (widget.responding
                            ? context.l10n.tutorThinking
                            : (widget.interrupted
                                  ? context.l10n.tutorThinkingStopped
                                  : context.l10n.tutorThinkingDone)),
                  style: context.textStyles.bodySmall?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              AppIconButton(
                icon: _expanded ? AppIcons.arrowUp : AppIcons.arrowDown,
                tooltip: context.l10n.tutorThinking,
                onPressed: () => setState(() => _expanded = !_expanded),
              ),
            ],
          ),
          if (_expanded)
            for (final item in widget.activities)
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xl,
                  bottom: AppSpacing.s,
                ),
                child: Row(
                  children: [
                    Icon(
                      item.state == 'completed'
                          ? AppIcons.check
                          : AppIcons.hint,
                      size: AppIconSizes.xs,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.s),
                    Expanded(
                      child: Text(
                        '${_label(item)}${item.state == 'failed'
                            ? ' · ${context.l10n.tutorActivityFailed}'
                            : item.state == 'background'
                            ? ' · ${context.l10n.tutorActivityBackground}'
                            : ''}',
                        style: context.textStyles.bodySmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
