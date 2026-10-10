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
import 'skill_section.dart';

/// 一个知识点的详情：状态和原因、最近 5 次、前置和后续、本章的细分知识点、「练这个」。
/// 横屏在右侧，竖屏在底部面板里。
class GraphDetailPanel extends ConsumerWidget {
  const GraphDetailPanel({
    super.key,
    required this.point,
    required this.snapshot,
    required this.onSelect,
    required this.onClose,
    this.pinActions = false,
  });

  final KnowledgePoint point;
  final LearningSnapshot? snapshot;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  /// true：详情在上面滚动，「练这个」和「打开这一章」钉在底部（横屏右边的面板，放在有限的高度里）；
  /// false：全部排成一列（底部面板里，外面套滚动）。
  final bool pinActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final nameOf = ref.watch(kpNameProvider);
    final snap = snapshot;
    final status = snap?.statusOf(point.id) ?? KpStatus.notStarted;
    final mastery = snap?.masteryOf(point.id);
    final why = snap?.explain(point.id);
    final weak = why?.weakPrerequisite;
    final graph = snap?.graph;
    final successors = graph?.successors(point.id) ?? const <String>[];
    final recent = snap?.mastery[point.id]?.recent ?? const <bool>[];

    // 前置里最弱的那个标"先补这个"
    final prerequisites = graph?.prerequisites(point.id) ?? const <String>[];

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MasteryRing(
              value: mastery,
              from: mastery == null ? null : 0,
              tone: status.tone,
              emptyLabel: l10n.kpStatusNotStarted,
            ),
            const SizedBox(width: AppSpacing.l),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(point.name, style: context.textStyles.titleLarge),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    point.chapter,
                    style: context.textStyles.bodyMedium?.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.s),
                  TagChip(
                    label: l10n.kpStatusLabel(status),
                    icon: status.icon,
                    tone: status.tone,
                  ),
                ],
              ),
            ),
            AppIconButton(
              tooltip: l10n.graphPanelClose,
              icon: AppIcons.close,
              onPressed: onClose,
            ),
          ],
        ),
        if (why != null) ...[
          const SizedBox(height: AppSpacing.l),
          AppCallout(
            tone: status.tone == AppTone.neutral
                ? AppTone.neutral
                : status.tone,
            icon: status.icon,
            label: l10n.graphPanelWhy,
            message: l10n.kpWhy(why, nameOf),
          ),
        ],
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
          label: weak == null
              ? l10n.graphPanelPractice
              : l10n.graphPanelPracticeFirst(nameOf(weak)),
          onPressed: () => startKpPractice(context, ref, weak ?? point.id),
        ),
        const SizedBox(height: AppSpacing.s),
        AppButton.outline(
          label: l10n.graphPanelOpenChapter,
          onPressed: () => context.push(AppRoutes.practiceKp(point.id)),
        ),
      ],
    );

    if (pinActions) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: SingleChildScrollView(child: details)),
          const SizedBox(height: AppSpacing.l),
          actions,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        details,
        const SizedBox(height: AppSpacing.xl),
        actions,
      ],
    );
  }
}

/// 最近一次作答的对错小点：对是绿的，错是珊瑚橙的（颜色之外位置也有顺序：最新的在右边）。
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
