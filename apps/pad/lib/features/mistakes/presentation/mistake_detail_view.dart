import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/skill_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../practice/practice.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_entry.dart';
import 'widgets/mistake_draft_card.dart';

/// 错题详情：题目 → 知识点与错因 → 讲题时发现的误解（有才显示）→ 掌握进度 → 答案与方法（默认遮住）
/// → 复习记录 → 操作。
class MistakeDetailView extends ConsumerStatefulWidget {
  const MistakeDetailView({super.key, required this.mistakeId, this.onDeleted});

  final String mistakeId;
  final VoidCallback? onDeleted;

  @override
  ConsumerState<MistakeDetailView> createState() => _MistakeDetailViewState();
}

class _MistakeDetailViewState extends ConsumerState<MistakeDetailView> {
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).track('mistake_view');
  }

  Future<void> _redo(MistakeEntry entry) async {
    final store = ref.read(tutorSessionRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final session = await store.create(entry.problem);
    await store.save(session.copyWith(mistakeId: entry.id));
    analytics.track('mistake_redo');
    if (mounted) await context.push(AppRoutes.tutor(session.id));
  }

  Future<void> _toggleMastered(MistakeEntry entry) async {
    final now = ref.read(clockProvider).now();
    final repository = ref.read(mistakeRepositoryProvider);
    // 先取好 toaster 和文案：保存之后详情页可能已经换成别的内容
    final toaster = AppToaster.of(context);
    final l10n = context.l10n;
    final updated = entry.isActive
        ? entry.copyWith(masteredAt: now)
        : entry.copyWith(
            masteredAt: null,
            review: entry.review.copyWith(dueAt: now),
          );
    await repository.save(updated);
    if (!entry.isActive) return;
    ref.read(analyticsProvider).track('mistake_mark_mastered');
    // 真的掌握了一道题：给一个确认，并且可以撤销（学生随时可能点错）
    showAppToastOn(
      toaster,
      l10n.mistakesMarkedMastered,
      tone: AppTone.success,
      actionLabel: l10n.commonUndo,
      onAction: () => unawaited(repository.save(entry)),
    );
  }

  Future<void> _setCause(MistakeEntry entry, ErrorCause cause) => ref
      .read(mistakeRepositoryProvider)
      .save(entry.copyWith(errorCause: cause));

  Future<void> _delete(MistakeEntry entry) async {
    final l10n = context.l10n;
    final ok = await showAppConfirm(
      context: context,
      title: l10n.mistakesDeleteTitle,
      message: l10n.mistakesDeleteMessage,
      confirmLabel: l10n.commonDelete,
      cancelLabel: l10n.commonCancel,
      destructive: true,
    );
    if (!ok) return;
    await ref.read(mistakeRepositoryProvider).delete(entry.id);
    ref.read(analyticsProvider).track('mistake_delete');
    widget.onDeleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entry = ref.watch(mistakeByIdProvider(widget.mistakeId)).value;
    if (entry == null) {
      return EmptyView(icon: AppIcons.box, title: l10n.mistakesNotFound);
    }
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final now = ref.watch(clockProvider).now();

    return ListView(
      padding: PageBody.paddingFor(context.windowSize),
      children: [
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProblemView(problem: entry.problem, showImage: true),
              const SizedBox(height: AppSpacing.m),
              ProblemExplainButton(problem: entry.problem),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final id in entry.knowledgePointIds)
              TagChip(
                label: catalog?.nameOf(id) ?? id,
                icon: AppIcons.knowledge,
              ),
            AppMenuButton<ErrorCause>(
              tooltip: l10n.mistakesChangeCause,
              onSelected: (cause) => _setCause(entry, cause),
              items: [
                for (final cause in ErrorCause.values)
                  AppMenuItem(value: cause, label: l10n.errorCauseLabel(cause)),
              ],
              child: TagChip(
                label: entry.errorCause == null
                    ? l10n.mistakesSetCause
                    : l10n.errorCauseLabel(entry.errorCause!),
                icon: AppIcons.edit,
                tone: AppTone.corrective,
                subtle: true,
              ),
            ),
            TagChip(
              label: entry.needsEnrichment
                  ? l10n.mistakesPendingAnswer
                  : entry.isActive
                  ? l10n.dueLabel(entry.review.dueAt, now)
                  : l10n.mistakesStatusMastered,
              icon: AppIcons.review,
              tone: !entry.isActive
                  ? AppTone.success
                  : entry.isDue(now)
                  ? AppTone.hint
                  : AppTone.neutral,
              subtle: true,
            ),
          ],
        ),
        if (entry.diagnosis case final diagnosis?
            when diagnosis.trim().isNotEmpty) ...[
          const SizedBox(height: AppSpacing.l),
          _DiagnosisSection(entry: entry),
        ],
        const SizedBox(height: AppSpacing.l),
        _MasterySection(entry: entry),
        const SizedBox(height: AppSpacing.l),
        _AnswerSection(
          entry: entry,
          revealed: _revealed,
          onReveal: () => setState(() => _revealed = true),
        ),
        // 草稿里可能写着答案：跟答案一起揭开才给看
        if (_revealed) MistakeDraftCard(sessionId: entry.sessionId),
        if (entry.review.history.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.l),
          SectionHeader(title: l10n.mistakesHistory),
          for (final record in entry.review.history.reversed)
            AppListTile(
              leading: Icon(switch (record.outcome) {
                ReviewOutcome.independent => AppIcons.success,
                ReviewOutcome.withHelp => AppIcons.hint,
                ReviewOutcome.wrong => AppIcons.retry,
              }),
              title: Text(l10n.reviewOutcomeLabel(record.outcome)),
              trailing: Text(l10n.shortDate(record.at)),
            ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Wrap(
          spacing: AppSpacing.m,
          runSpacing: AppSpacing.m,
          children: [
            AppButton.primary(
              onPressed: () => _redo(entry),
              icon: AppIcons.learn,
              label: l10n.mistakesRedo,
            ),
            AppButton.secondary(
              onPressed: () => _toggleMastered(entry),
              icon: entry.isActive ? AppIcons.doneAll : AppIcons.undo,
              label: entry.isActive
                  ? l10n.mistakesMarkMastered
                  : l10n.mistakesUnmarkMastered,
            ),
            AppButton.danger(
              kind: AppButtonKind.text,
              onPressed: () => _delete(entry),
              icon: AppIcons.delete,
              label: l10n.commonDelete,
            ),
          ],
        ),
      ],
    );
  }
}

class _AnswerSection extends StatelessWidget {
  const _AnswerSection({
    required this.entry,
    required this.revealed,
    required this.onReveal,
  });

  final MistakeEntry entry;
  final bool revealed;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasAnswer =
        entry.finalAnswer != null || entry.methodPoints.isNotEmpty;
    if (!hasAnswer) {
      return AppCard(child: Text(l10n.mistakesNoAnswerYet));
    }
    if (!revealed) {
      return AppCard(
        onTap: onReveal,
        child: Row(
          children: [
            const Icon(AppIcons.hide),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Text(
                l10n.mistakesRevealHint,
                style: context.textStyles.bodyLarge,
              ),
            ),
            AppButton.secondary(
              onPressed: onReveal,
              size: AppButtonSize.medium,
              label: l10n.mistakesReveal,
            ),
          ],
        ),
      );
    }
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (entry.finalAnswer != null) ...[
            Text(l10n.mistakesAnswer, style: context.textStyles.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            MathText(entry.finalAnswer!, style: context.textStyles.titleMedium),
            const SizedBox(height: AppSpacing.m),
          ],
          if (entry.methodPoints.isNotEmpty) ...[
            Text(l10n.mistakesMethod, style: context.textStyles.titleSmall),
            for (final point in entry.methodPoints)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: MathText(
                  '• $point',
                  style: context.textStyles.bodyLarge,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// 讲题时 AI 确认的误解（docs/product/features/mistakes.md「讲题时发现的误解」）：
/// 只陈述当时的误解，带"AI 生成"标识；错因以上面学生选的为准，这里不改它。
class _DiagnosisSection extends ConsumerWidget {
  const _DiagnosisSection({required this.entry});

  final MistakeEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final diagnosis = entry.diagnosis?.trim() ?? '';
    // 收尾时选出了这条误解属于哪个细则才有「练一组」；细则目录读不到时先不显示
    final skillId = entry.focusSkill;
    final skill = skillId == null
        ? null
        : ref.watch(skillCatalogProvider).value?.byId(skillId);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.mistakesDiagnosisLabel,
                  style: context.textStyles.titleSmall,
                ),
              ),
              const SizedBox(width: AppSpacing.s),
              AiBadge(label: l10n.aiGeneratedLabel),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          MathText(diagnosis, style: context.textStyles.bodyLarge),
          if (skill != null) ...[
            const SizedBox(height: AppSpacing.m),
            AppButton.secondary(
              onPressed: () => startSkillPractice(context, ref, skill),
              icon: AppIcons.practice,
              label: l10n.mistakesPracticeMisconception,
            ),
          ],
        ],
      ),
    );
  }
}

/// 掌握进度：复习间隔的每一级是一段，走完最后一级就是已掌握（整条变绿）。
class _MasterySection extends StatelessWidget {
  const _MasterySection({required this.entry});

  final MistakeEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final total = const ReviewScheduler().intervals.length;
    final mastered = !entry.isActive;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.mistakesMastery,
                  style: context.textStyles.titleSmall,
                ),
              ),
              Text(
                mastered
                    ? l10n.mistakesStatusMastered
                    : l10n.mistakesMasteryStep(entry.review.level, total),
                style: context.textStyles.labelLarge?.copyWith(
                  color: mastered
                      ? context.tone(AppTone.success).onContainer
                      : context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s),
          MasteryMeter(
            steps: total,
            filled: entry.review.level,
            mastered: mastered,
            semanticsLabel: l10n.mistakesMastery,
          ),
        ],
      ),
    );
  }
}

/// 窄窗下的错题详情页。
class MistakeDetailPage extends StatelessWidget {
  const MistakeDetailPage({super.key, required this.mistakeId});

  final String mistakeId;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: Text(context.l10n.mistakesDetailTitle),
      body: PageBody(
        maxWidth: AppSizes.contentMedium,
        padding: EdgeInsets.zero,
        child: MistakeDetailView(
          mistakeId: mistakeId,
          onDeleted: () => context.pop(),
        ),
      ),
    );
  }
}
