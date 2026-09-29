import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../review/review.dart';
import '../../tutor/tutor.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_entry.dart';

/// 错题详情：题目 → 知识点与错因 → 答案与方法（默认遮住）→ 复习记录 → 操作。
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
    final session = await ref
        .read(tutorSessionRepositoryProvider)
        .create(entry.problem);
    ref.read(analyticsProvider).track('mistake_redo');
    if (mounted) await context.push(AppRoutes.tutor(session.id));
  }

  Future<void> _toggleMastered(MistakeEntry entry) async {
    final now = ref.read(clockProvider).now();
    final repository = ref.read(mistakeRepositoryProvider);
    // 先取好 messenger 和文案：保存之后详情页可能已经换成别的内容
    final messenger = ScaffoldMessenger.of(context);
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
      messenger,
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
      return EmptyView(
        icon: Icons.inventory_2_outlined,
        title: l10n.mistakesNotFound,
      );
    }
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final now = ref.watch(clockProvider).now();

    return ListView(
      padding: PageBody.paddingFor(context.windowSize),
      children: [
        AppCard(child: ProblemView(problem: entry.problem, showImage: true)),
        const SizedBox(height: AppSpacing.l),
        Wrap(
          spacing: AppSpacing.s,
          runSpacing: AppSpacing.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final id in entry.knowledgePointIds)
              TagChip(
                label: catalog?.nameOf(id) ?? id,
                icon: Icons.account_tree_outlined,
              ),
            AppMenuButton<ErrorCause>(
              tooltip: l10n.mistakesChangeCause,
              onSelected: (cause) => _setCause(entry, cause),
              itemBuilder: (context) => [
                for (final cause in ErrorCause.values)
                  PopupMenuItem(
                    value: cause,
                    child: Text(l10n.errorCauseLabel(cause)),
                  ),
              ],
              child: TagChip(
                label: entry.errorCause == null
                    ? l10n.mistakesSetCause
                    : l10n.errorCauseLabel(entry.errorCause!),
                icon: Icons.edit_outlined,
                tone: AppTone.corrective,
              ),
            ),
            TagChip(
              label: entry.isActive
                  ? l10n.dueLabel(entry.review.dueAt, now)
                  : l10n.mistakesStatusMastered,
              icon: Icons.event_repeat_rounded,
              tone: !entry.isActive
                  ? AppTone.success
                  : entry.isDue(now)
                  ? AppTone.hint
                  : AppTone.neutral,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.l),
        _MasterySection(entry: entry),
        const SizedBox(height: AppSpacing.l),
        _AnswerSection(
          entry: entry,
          revealed: _revealed,
          onReveal: () => setState(() => _revealed = true),
        ),
        if (entry.review.history.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.l),
          SectionHeader(title: l10n.mistakesHistory),
          for (final record in entry.review.history.reversed)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(switch (record.outcome) {
                ReviewOutcome.independent => Icons.check_circle_outline_rounded,
                ReviewOutcome.withHelp => Icons.lightbulb_outline_rounded,
                ReviewOutcome.wrong => Icons.replay_rounded,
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
              icon: Icons.school_outlined,
              label: l10n.mistakesRedo,
            ),
            AppButton.outline(
              onPressed: () => _toggleMastered(entry),
              icon: entry.isActive
                  ? Icons.done_all_rounded
                  : Icons.undo_rounded,
              label: entry.isActive
                  ? l10n.mistakesMarkMastered
                  : l10n.mistakesUnmarkMastered,
            ),
            AppButton.danger(
              kind: AppButtonKind.text,
              onPressed: () => _delete(entry),
              icon: Icons.delete_outline_rounded,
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
            const Icon(Icons.visibility_off_outlined),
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
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.mistakesDetailTitle)),
      body: MistakeDetailView(
        mistakeId: mistakeId,
        onDeleted: () => context.pop(),
      ),
    );
  }
}
