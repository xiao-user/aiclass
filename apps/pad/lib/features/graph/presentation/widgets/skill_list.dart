import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/skill_catalog.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../../shared/domain/skill.dart';
import '../../../learning/learning.dart';

/// 「展开细则」的列表视图：按学期分组，每个章级知识点下面缩进列出它的细分知识点。
/// 窄窗口、字号放大到 130% 以上、读屏软件下自动用它；地图上能做的事这里都能做。
class SkillList extends StatelessWidget {
  const SkillList({
    super.key,
    required this.points,
    required this.catalog,
    required this.snapshot,
    required this.kpName,
    required this.onSelect,
    this.selected,
    this.gradeFilter,
    this.termFilter,
    this.weakOnly = false,
  });

  final List<KnowledgePoint> points;
  final SkillCatalog catalog;
  final LearningSnapshot? snapshot;
  final String Function(String kpId) kpName;
  final ValueChanged<String> onSelect;

  /// 选中的细则 id，或章级知识点 id。
  final String? selected;
  final Grade? gradeFilter;
  final Term? termFilter;
  final bool weakOnly;

  bool _show(KnowledgePoint p) {
    final picked = catalog.byId(selected ?? '')?.kpId ?? selected;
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
    // 拍平成一列：学期标题、章级知识点、细则……，长列表按需构建
    final items = <Object>[];
    (Grade, Term)? last;
    final visible =
        [
          for (final p in points)
            if (_show(p)) p,
        ]..sort(
          (a, b) => a.grade != b.grade
              ? a.grade.index - b.grade.index
              : a.term.index - b.term.index,
        );
    for (final p in visible) {
      if (last != (p.grade, p.term)) {
        last = (p.grade, p.term);
        items.add(last);
      }
      items.add(p);
      items.addAll(catalog.ofKp(p.id));
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        if (item is (Grade, Term)) {
          return Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.l,
              bottom: AppSpacing.s,
            ),
            child: Text(
              l10n.graphGradeColumn(
                l10n.gradeLabel(item.$1),
                item.$2 == Term.upper
                    ? l10n.practiceTermUp
                    : l10n.practiceTermDown,
              ),
              style: context.textStyles.titleMedium,
            ),
          );
        }
        if (item is KnowledgePoint) {
          final status = snapshot?.statusOf(item.id) ?? KpStatus.notStarted;
          return Padding(
            padding: const EdgeInsets.only(
              top: AppSpacing.s,
              bottom: AppSpacing.s,
            ),
            child: _KpHeader(
              name: kpName(item.id),
              chapter: item.chapterNumber,
              status: status,
              selected: selected == item.id,
              onTap: () => onSelect(item.id),
            ),
          );
        }
        final skill = item as Skill;
        return Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.l,
            bottom: AppSpacing.s,
          ),
          child: _SkillRow(
            skill: skill,
            kpName: kpName(skill.kpId),
            status: snapshot?.statusOf(skill.kpId) ?? KpStatus.notStarted,
            selected: selected == skill.id,
            onTap: () => onSelect(skill.id),
          ),
        );
      },
    );
  }
}

class _KpHeader extends StatelessWidget {
  const _KpHeader({
    required this.name,
    required this.chapter,
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final String chapter;
  final KpStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      button: true,
      selected: selected,
      label: l10n.graphNodeLabelNew(name, l10n.kpStatusLabel(status)),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$name · $chapter',
                style: context.textStyles.titleSmall?.copyWith(
                  color: HubPalette.onHub,
                  fontWeight: selected ? FontWeight.w700 : null,
                ),
              ),
            ),
            TagChip(
              label: l10n.kpStatusLabel(status),
              icon: status.icon,
              tone: status.tone,
            ),
          ],
        ),
      ),
    );
  }
}

class _SkillRow extends StatelessWidget {
  const _SkillRow({
    required this.skill,
    required this.kpName,
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final Skill skill;
  final String kpName;
  final KpStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final started = status != KpStatus.notStarted;
    final accent = started
        ? context.tone(status.tone).accent
        : HubPalette.onHubMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: context.l10n.graphSkillSemantics(skill.name, kpName),
      excludeSemantics: true,
      onTap: onTap,
      child: HubGlassCard(
        onTap: onTap,
        selected: selected,
        padding: AppInsets.callout,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: started ? accent : AppColors.transparent,
                  border: Border.all(
                    color: accent,
                    width: AppSizes.borderStrong,
                  ),
                ),
                child: const SizedBox.square(dimension: AppSizes.recentDot),
              ),
            ),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    skill.name,
                    style: context.textStyles.titleSmall?.copyWith(
                      color: HubPalette.onHub,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    skill.definition,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textStyles.bodySmall?.copyWith(
                      color: HubPalette.onHubSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
