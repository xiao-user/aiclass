import 'package:flutter/widgets.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../learning/learning.dart';

/// 两类节点详情共用：上方真实统计，下方完整蓝色内容与操作一起滚动。
class GraphMasteryOverview extends StatelessWidget {
  const GraphMasteryOverview({
    super.key,
    required this.title,
    required this.kpId,
    required this.snapshot,
    required this.explanation,
    required this.details,
    required this.actions,
    required this.bounded,
    this.chapterName,
  });

  final String title, kpId, explanation;
  final String? chapterName;
  final LearningSnapshot? snapshot;
  final Widget details, actions;
  final bool bounded;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final snap = snapshot;
    // 只数这一科的（学情是九科一张表）
    final counts = snap?.countByStatus(
      where: (id) => snap.graph.subjectOf(id) == snap.graph.subjectOf(kpId),
    );
    final mastery = snap?.masteryOf(kpId);
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
        AppSpacing.l,
      ),
      child: Row(
        children: [
          Expanded(
            child: HubMetric(
              value: snap == null ? '—' : '${counts?[KpStatus.mastered] ?? 0}',
              label: l10n.kpStatusLabel(KpStatus.mastered),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: HubMetric(
              value: snap == null ? '—' : '${counts?[KpStatus.learning] ?? 0}',
              label: l10n.kpStatusLabel(KpStatus.learning),
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              AppIcons.knowledge,
              color: HubPalette.onHub,
              size: AppIconSizes.m,
            ),
            const SizedBox(width: AppSpacing.s),
            Expanded(
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: context.textStyles.titleLarge?.copyWith(
                  color: HubPalette.onHub,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.l),
        HubMasteryValue(
          value: mastery == null
              ? l10n.graphUntested
              : '${(mastery * 100).round()}%',
          label: chapterName == null
              ? l10n.graphMasteryValueLabel
              : l10n.graphChapterMasteryValueLabel,
          unknown: mastery == null,
        ),
        if (chapterName case final chapter?) ...[
          const SizedBox(height: AppSpacing.s),
          Text(
            l10n.graphSkillMasteryScope(chapter),
            textAlign: TextAlign.center,
            style: context.textStyles.bodySmall?.copyWith(
              color: HubPalette.onHub,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.m),
        Text(
          l10n.graphPanelWhy,
          textAlign: TextAlign.center,
          style: context.textStyles.labelLarge?.copyWith(
            color: HubPalette.onHub,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        Text(
          explanation,
          textAlign: TextAlign.center,
          style: context.textStyles.bodyMedium?.copyWith(
            color: HubPalette.onHub,
          ),
        ),
      ],
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        content,
        const SizedBox(height: AppSpacing.l),
        actions,
        const SizedBox(height: AppSpacing.xl),
        details,
      ],
    );
    if (!bounded) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          HubBlock(hue: HubHue.blue, child: body),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: HubBlock(
            hue: HubHue.blue,
            child: SingleChildScrollView(
              key: ValueKey((kpId, title)),
              child: body,
            ),
          ),
        ),
      ],
    );
  }
}
