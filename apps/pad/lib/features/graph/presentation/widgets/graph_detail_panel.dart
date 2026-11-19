import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';
import '../../../practice/practice.dart';
import '../graph_labels.dart';
import 'graph_mastery_overview.dart';
import 'skill_section.dart';

class GraphDetailPanel extends ConsumerWidget {
  const GraphDetailPanel({
    super.key,
    required this.point,
    required this.snapshot,
    required this.onSelect,
    this.bounded = false,
  });

  final KnowledgePoint point;
  final LearningSnapshot? snapshot;
  final ValueChanged<String> onSelect;

  final bool bounded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final nameOf = ref.watch(kpNameProvider);
    final snap = snapshot;
    final status = snap?.statusOf(point.id) ?? KpStatus.notStarted;
    final why = snap?.explain(point.id);
    final weak = why?.weakPrerequisite;
    final graph = snap?.graph;
    final successors = graph?.successors(point.id) ?? const <String>[];
    final recent = snap?.mastery[point.id]?.recent ?? const <bool>[];

    final prerequisites = graph?.prerequisites(point.id) ?? const <String>[];

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(point.chapter, style: context.textStyles.titleMedium),
        const SizedBox(height: AppSpacing.s),
        TagChip(
          label: l10n.kpStatusLabel(status),
          icon: status.icon,
          tone: status.tone,
        ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.l),
          Row(
            children: [
              Text(
                l10n.graphPanelRecent,
                style: context.textStyles.labelLarge?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.m),
              for (final right in recent) ...[
                _Dot(right: right),
                const SizedBox(width: AppSpacing.xs),
              ],
            ],
          ),
        ],
        if (prerequisites.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xl),
          Text(
            l10n.graphPanelPrerequisites,
            style: context.textStyles.titleMedium,
          ),
          const SizedBox(height: AppSpacing.s),
          for (final id in prerequisites)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: _RelatedRow(
                id: id,
                name: nameOf(id),
                snapshot: snap,
                firstHere: id == weak,
                onTap: () => onSelect(id),
              ),
            ),
        ],
        if (successors.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.l),
          Text(
            l10n.graphPanelSuccessors,
            style: context.textStyles.titleMedium,
          ),
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            children: [
              for (final id in successors)
                AppChip(label: nameOf(id), onPressed: () => onSelect(id)),
            ],
          ),
        ],
        SkillSection(kpId: point.id),
      ],
    );

    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppButton.primary(
          onColor: true,
          expand: true,
          icon: AppIcons.practice,
          label: weak == null
              ? l10n.graphPanelPractice
              : l10n.graphPanelPracticeFirst(nameOf(weak)),
          onPressed: () => startKpPractice(context, ref, weak ?? point.id),
        ),
        const SizedBox(height: AppSpacing.s),
        AppButton.primary(
          expand: true,
          label: l10n.graphPanelOpenChapter,
          onPressed: () => context.push(AppRoutes.practiceKp(point.id)),
        ),
      ],
    );

    return GraphMasteryOverview(
      title: point.name,
      kpId: point.id,
      snapshot: snapshot,
      explanation: why == null
          ? l10n.graphWhyNotStarted
          : l10n.kpWhy(why, nameOf),
      details: details,
      actions: actions,
      bounded: bounded,
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.right});

  final bool right;

  @override
  Widget build(BuildContext context) {
    final colors = context.tone(right ? AppTone.success : AppTone.corrective);
    return Container(
      width: AppSizes.recentDot,
      height: AppSizes.recentDot,
      decoration: BoxDecoration(color: colors.accent, shape: BoxShape.circle),
    );
  }
}

class _RelatedRow extends StatelessWidget {
  const _RelatedRow({
    required this.id,
    required this.name,
    required this.snapshot,
    required this.firstHere,
    required this.onTap,
  });

  final String id;
  final String name;
  final LearningSnapshot? snapshot;
  final bool firstHere;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = snapshot?.statusOf(id) ?? KpStatus.notStarted;
    return AppCard(
      onTap: onTap,
      padding: AppInsets.callout,
      child: Row(
        children: [
          MasteryRing(
            value: snapshot?.masteryOf(id),
            size: AppSizes.masteryRingTiny,
            tone: status.tone,
            showPercent: false,
            child: Icon(status.icon, size: AppIconSizes.xs),
          ),
          const SizedBox(width: AppSpacing.m),
          Expanded(child: Text(name, style: context.textStyles.bodyLarge)),
          if (firstHere)
            TagChip(
              label: l10n.graphPanelFirstHere,
              icon: AppIcons.route,
              tone: AppTone.corrective,
            ),
        ],
      ),
    );
  }
}
