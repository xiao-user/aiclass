import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../learning/learning.dart';
import '../../data/practice_providers.dart';
import '../../domain/practice_models.dart';
import '../practice_labels.dart';
import '../start_practice.dart';
import 'resume_card.dart';
import 'set_card.dart';

/// 首页的"AI 为你选好的下一步"：练习里排第一的那一组，带"为什么"，点开始就做；
/// 有没做完的一组时，换成「继续上次的练习」。
///
/// 推荐要等网关：还没回来、没联网、出错时什么都不显示（首页不能因为这张卡片报错或转圈）。
class NextStepCard extends ConsumerWidget {
  const NextStepCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final resumable = ref.watch(resumableSessionProvider).value;
    final nameOf = ref.watch(kpNameProvider);

    if (resumable != null) {
      return ResumeCard(
        session: resumable,
        title: nameOf(resumable.plan.focusKp),
        onResume: () => resumeSession(context, ref, resumable),
        onDiscard: () async {
          await ref.read(practiceSessionRepositoryProvider).clear();
          ref.invalidate(resumableSessionProvider);
        },
      );
    }

    final plan = ref
        .watch(recommendationsProvider)
        .value
        ?.where(
          (s) =>
              s.kind == PracticeSetKind.mixed ||
              s.kind == PracticeSetKind.diagnostic,
        )
        .firstOrNull;
    if (plan == null) return const SizedBox.shrink();

    final snapshot = ref.watch(learningSnapshotProvider).value;
    final diagnostic = plan.kind == PracticeSetKind.diagnostic;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(title: l10n.homeNextStepTitle),
        PracticeSetCard(
          plan: plan,
          primary: true,
          title: diagnostic
              ? l10n.practiceDiagnosticTitle(plan.size)
              : nameOf(plan.focusKp),
          reasons: [
            for (final r in plan.reasons) l10n.planReasonText(r, nameOf),
          ],
          mastery: diagnostic ? null : snapshot?.masteryOf(plan.focusKp),
          onStart: () => startPlan(context, ref, plan),
        ),
      ],
    );
  }
}
