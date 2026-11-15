import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../learning/learning.dart';
import '../../data/practice_providers.dart';
import '../../domain/practice_models.dart';
import '../next_step.dart';
import '../practice_labels.dart';
import '../start_practice.dart';

/// 主推块：首页和练习页的"AI 为你选好的下一步"。
///
/// 四种样子（见 [NextStep]）：继续没做完的一组、今天约定的组数做满了、推荐的一组、
/// 别的科目还没有题时从当前这一章开始。
/// 整块可点；[extra] 仅放用途不同的次要操作（练习页的"换一组"）。
class NextStepBlock extends ConsumerWidget {
  const NextStepBlock({super.key, required this.step, this.extra});

  final NextStep step;
  final Widget? extra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final nameOf = ref.watch(kpNameProvider);

    Widget? actions({Widget? second}) => second == null && extra == null
        ? null
        : Wrap(
            spacing: AppSpacing.m,
            runSpacing: AppSpacing.s,
            children: [?second, ?extra],
          );

    switch (step) {
      case ResumeStep(:final session):
        final title = nameOf(session.plan.focusKp);
        final progress = l10n.practiceResumeProgress(
          session.answers.length,
          session.total,
        );
        return HubHeroBlock(
          art: const HubIllustration(asset: HubAssets.practice),
          title: l10n.practiceResumeTitle,
          lines: ['$title · $progress'],
          lineIcon: AppIcons.practice,
          semanticsLabel:
              '${l10n.practiceResumeTitle}，$title，$progress，${l10n.practiceResumeAction}',
          onTap: () => resumeSession(context, ref, session),
          actions: actions(
            second: HubPill(
              label: l10n.practiceResumeDiscard,
              onTap: () async {
                await ref.read(practiceSessionRepositoryProvider).clear();
                ref.invalidate(resumableSessionProvider);
              },
            ),
          ),
        );
      case QuotaStep(:final limit):
        return HubHeroBlock(
          art: const HubIllustration(asset: HubAssets.practice),
          hue: HubHue.green,
          caption: l10n.homeNextStepTitle,
          title: l10n.practiceQuotaTitle(limit),
          body: l10n.hubQuotaBody,
        );
      case ChapterStartStep(:final kpId):
        final snapshot = ref.watch(learningSnapshotProvider).value;
        final title = l10n.practiceStartChapterTitle(nameOf(kpId));
        return HubHeroBlock(
          art: const HubIllustration(asset: HubAssets.practice),
          caption: l10n.homeNextStepTitle,
          title: title,
          ring: HubMasteryRing(
            value: snapshot?.masteryOf(kpId),
            emptyLabel: l10n.kpStatusNotStarted,
          ),
          semanticsLabel:
              '${l10n.homeNextStepTitle}，$title，${l10n.practiceStart}',
          onTap: () => startKpPractice(context, ref, kpId),
          actions: actions(),
        );
      case PlanStep(:final plan):
        final snapshot = ref.watch(learningSnapshotProvider).value;
        final diagnostic = plan.kind == PracticeSetKind.diagnostic;
        final diagnosis = _isDiagnosisPlan(plan);
        final title = diagnostic
            ? l10n.hubDiagnosticTitle
            : _planTitle(ref, plan, nameOf);
        final reasons = [
          for (final r in plan.reasons) l10n.planReasonText(r, nameOf),
        ];
        final meta = l10n.practiceCardMeta(plan.size, plan.estimatedMinutes);
        return HubHeroBlock(
          art: const HubIllustration(asset: HubAssets.practice),
          // "AI 为你选好的下一步"是 AI 推荐的标识（最上面一行小字），标签是这一组的种类
          caption: l10n.homeNextStepTitle,
          tag: diagnostic
              ? null
              : HubPill(
                  icon: diagnosis ? AppIcons.diagnosis : plan.kind.icon,
                  label: diagnosis
                      ? l10n.practiceKindDiagnosis
                      : l10n.practiceKindLabel(plan.kind),
                ),
          title: title,
          lines: diagnostic ? const [] : reasons.take(1).toList(),
          meta: meta,
          ring: diagnostic
              ? null
              : HubMasteryRing(
                  value: snapshot?.masteryOf(plan.focusKp),
                  emptyLabel: l10n.kpStatusNotStarted,
                ),
          semanticsLabel:
              '${l10n.homeNextStepTitle}，$title，${l10n.practiceStart}',
          onTap: () => startPlan(context, ref, plan),
          actions: actions(),
        );
    }
  }
}

/// 小块里的一组练习（挑战、没做完时的"为你精选"）：知识点名 + 一行说明 + 种类胶囊，点整块开始。
class PlanBlock extends ConsumerWidget {
  const PlanBlock({super.key, required this.plan, required this.hue});

  final PracticeSetPlan plan;
  final HubHue hue;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final nameOf = ref.watch(kpNameProvider);
    final diagnostic = plan.kind == PracticeSetKind.diagnostic;
    final diagnosis = _isDiagnosisPlan(plan);
    final title = diagnostic
        ? l10n.hubDiagnosticTitle
        : _planTitle(ref, plan, nameOf);
    final reason = plan.reasons.isEmpty
        ? l10n.practiceCardMeta(plan.size, plan.estimatedMinutes)
        : l10n.planReasonText(plan.reasons.first, nameOf);
    final kindLabel = diagnosis
        ? l10n.practiceKindDiagnosis
        : l10n.practiceKindLabel(plan.kind);
    return HubBlock(
      hue: hue,
      icon: diagnosis ? AppIcons.diagnosis : plan.kind.icon,
      title: title,
      subtitle: '$kindLabel · $reason',
      semanticsLabel: '$title，$kindLabel，${l10n.practiceStart}',
      onTap: () => startPlan(context, ref, plan),
    );
  }
}

bool _isDiagnosisPlan(PracticeSetPlan plan) =>
    plan.reasons.firstOrNull?.code == ReasonCode.diagnosis;

/// 针对误解的一组用细则名当标题（"销售盈亏问题"），拿不到时退回章名。
String _planTitle(
  WidgetRef ref,
  PracticeSetPlan plan,
  String Function(String id) nameOf,
) {
  final skill = plan.skill;
  final name = skill == null
      ? null
      : ref.watch(skillCatalogProvider).value?.byId(skill)?.name;
  return name ?? nameOf(plan.focusKp);
}

/// 今天到期的错题复习：本地的，不需要网络。
class ReviewBlock extends StatelessWidget {
  const ReviewBlock({super.key, required this.count, required this.onStart});

  final int count;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.amber,
      backgroundArt: ArtSlots.mistakesReview,
      icon: AppIcons.review,
      title: l10n.practiceReviewCardTitle,
      value: count.toString(),
      subtitle: l10n.hubDueLabel,
      onTap: onStart,
    );
  }
}

/// 「按章节练」：切到章节页签。
class ChaptersBlock extends StatelessWidget {
  const ChaptersBlock({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return HubBlock(
      hue: HubHue.mint,
      icon: AppIcons.knowledge,
      title: l10n.practiceChaptersBlockTitle,
      onTap: onOpen,
    );
  }
}
