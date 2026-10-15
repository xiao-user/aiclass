import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';
import '../graph_labels.dart';

/// 图谱的列表视图：和地图同一份数据，按年级、学期分组。窄窗口、字号放大到 130% 以上、
/// 读屏软件下自动用它；地图上能做的事这里都能做。
class GraphList extends StatelessWidget {
  const GraphList({
    super.key,
    required this.points,
    required this.snapshot,
    required this.nameOf,
    required this.onSelect,
    this.selected,
    this.gradeFilter,
    this.termFilter,
    this.weakOnly = false,
  });

  final List<KnowledgePoint> points;
  final LearningSnapshot? snapshot;
  final String Function(String id) nameOf;
  final ValueChanged<String> onSelect;
  final String? selected;
  final Grade? gradeFilter;
  final Term? termFilter;
  final bool weakOnly;

  bool _show(KnowledgePoint p) {
    final picked = selected;
    if (p.id == picked ||
        (picked != null &&
            snapshot?.graph.ancestors(picked).contains(p.id) == true)) {
      return true;
    }
    if (termFilter != null && p.term != termFilter) return false;
    if (gradeFilter != null && p.grade != gradeFilter) return false;
    if (!weakOnly) return true;
    final status = snapshot?.statusOf(p.id) ?? KpStatus.notStarted;
    return status == KpStatus.learning ||
        status == KpStatus.stuck ||
        status == KpStatus.dueReview;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final visible = [
      for (final p in points)
        if (_show(p)) p,
    ];
    final groups = <(Grade, Term), List<KnowledgePoint>>{};
    for (final p in visible) {
      groups.putIfAbsent((p.grade, p.term), () => []).add(p);
    }
    final keys = groups.keys.toList()
      ..sort(
        (a, b) =>
            a.$1 != b.$1 ? a.$1.index - b.$1.index : a.$2.index - b.$2.index,
      );

    return ListView(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      children: [
        for (final key in keys) ...[
          Text(
            l10n.graphGradeColumn(
              l10n.gradeLabel(key.$1),
              key.$2 == Term.upper
                  ? l10n.practiceTermUp
                  : l10n.practiceTermDown,
            ),
            style: context.textStyles.titleMedium,
          ),
          const SizedBox(height: AppSpacing.s),
          for (final p in groups[key]!)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.s),
              child: _Row(
                point: p,
                name: nameOf(p.id),
                snapshot: snapshot,
                selected: selected == p.id,
                onTap: () => onSelect(p.id),
              ),
            ),
          const SizedBox(height: AppSpacing.l),
        ],
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.point,
    required this.name,
    required this.snapshot,
    required this.selected,
    required this.onTap,
  });

  final KnowledgePoint point;
  final String name;
  final LearningSnapshot? snapshot;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = snapshot?.statusOf(point.id) ?? KpStatus.notStarted;
    final mastery = snapshot?.masteryOf(point.id);
    return Semantics(
      button: true,
      selected: selected,
      label: l10n.graphNodeSemantics(name, status, mastery),
      excludeSemantics: true,
      onTap: onTap,
      child: HubGlassCard(
        onTap: onTap,
        selected: selected,
        child: Row(
          children: [
            MasteryRing(
              value: mastery,
              size: AppSizes.masteryRingSmall,
              tone: status.tone,
              colors: MasteryRingColors(
                fill: context.tone(status.tone).accent,
                track: HubPalette.glassStrong,
                label: HubPalette.onHub,
              ),
            ),
            const SizedBox(width: AppSpacing.l),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: context.textStyles.titleMedium?.copyWith(
                      color: HubPalette.onHub,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    point.chapterNumber,
                    style: context.textStyles.bodyMedium?.copyWith(
                      color: HubPalette.onHubSecondary,
                    ),
                  ),
                ],
              ),
            ),
            TagChip(
              label: l10n.kpStatusLabel(status),
              icon: AppIcons.filled(status.icon),
              tone: status.tone,
            ),
          ],
        ),
      ),
    );
  }
}
