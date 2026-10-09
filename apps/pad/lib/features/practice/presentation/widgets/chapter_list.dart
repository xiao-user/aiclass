import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/knowledge_catalog.dart';
import '../../../../shared/data/profile_repository.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';
import '../../data/practice_providers.dart';

/// 「按章节」：按年级和上下册列出每个知识点，带掌握度；点进去是这一章的练习和全部题目。
class ChapterList extends ConsumerStatefulWidget {
  const ChapterList({super.key});

  @override
  ConsumerState<ChapterList> createState() => _ChapterListState();
}

class _ChapterListState extends ConsumerState<ChapterList> {
  Grade? _grade;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final grade =
        _grade ??
        ref.watch(currentProfileProvider.select((p) => p?.grade)) ??
        Grade.grade7;
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final stats = ref.watch(kpBankStatsProvider).value;

    if (catalog == null) return const LoadingView();

    final points = [
      for (final p in catalog.all)
        if (p.grade == grade) p,
    ];

    Widget section(Term term) {
      final items = [
        for (final p in points)
          if (p.term == term) p,
      ];
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${l10n.gradeLabel(grade)}${term == Term.upper ? l10n.practiceTermUp : l10n.practiceTermDown}',
            style: context.textStyles.titleMedium,
          ),
          const SizedBox(height: AppSpacing.s),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.s),
            StaggerIn(
              index: i,
              child: _ChapterRow(
                point: items[i],
                snapshot: snapshot,
                total: stats?[items[i].id]?.total,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
        ],
      );
    }

    return SingleChildScrollView(
      child: PageBody(
        maxWidth: AppSizes.contentMedium,
        padding: PageBody.paddingFor(context.windowSize)
            .copyWith(bottom: AppSizes.fabClearance),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppSegmented<Grade>(
                selected: grade,
                onChanged: (g) => setState(() => _grade = g),
                segments: [
                  for (final g in Grade.values)
                    AppSegment(value: g, label: l10n.gradeLabel(g)),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.l),
            section(Term.upper),
            section(Term.lower),
          ],
        ),
      ),
    );
  }
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({
    required this.point,
    required this.snapshot,
    required this.total,
  });

  final KnowledgePoint point;
  final LearningSnapshot? snapshot;

  /// 题库里这个知识点有多少题；null 表示还没取到。
  final int? total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = snapshot?.statusOf(point.id) ?? KpStatus.notStarted;
    return AppCard(
      onTap: () => context.push(AppRoutes.practiceKp(point.id)),
      child: Row(
        children: [
          MasteryRing(
            value: snapshot?.masteryOf(point.id),
            size: AppSizes.masteryRingSmall,
            tone: status.tone,
          ),
          const SizedBox(width: AppSpacing.l),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(point.name, style: context.textStyles.titleMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  [
                    point.chapterNumber,
                    if (total != null) l10n.practiceChapterCount(total!),
                  ].join(' · '),
                  style: context.textStyles.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          TagChip(
            label: l10n.kpStatusLabel(status),
            icon: status.icon,
            tone: status.tone,
          ),
          const SizedBox(width: AppSpacing.s),
          Icon(AppIcons.chevronRight, color: context.colors.onSurfaceVariant),
        ],
      ),
    );
  }
}
