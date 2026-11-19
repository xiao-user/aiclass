import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';

class ChapterGradePills extends StatelessWidget {
  const ChapterGradePills({
    super.key,
    required this.grade,
    required this.onChanged,
    this.grades = Grade.values,
  });

  final Grade grade;
  final ValueChanged<Grade> onChanged;
  final List<Grade> grades;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.s,
      children: [
        for (final g in grades)
          HubPill(
            glass: true,
            selected: g == grade,
            label: l10n.gradeLabel(g),
            onTap: () => onChanged(g),
          ),
      ],
    );
  }
}

class TextbookPill extends StatelessWidget {
  const TextbookPill({super.key});

  @override
  Widget build(BuildContext context) {
    return HubPill(
      glass: true,
      icon: AppIcons.textbook,
      label: context.l10n.practiceByTextbook,
      onTap: () => context.push(AppRoutes.practiceTextbook),
    );
  }
}

class ChapterBlocks extends ConsumerWidget {
  const ChapterBlocks({
    super.key,
    required this.grade,
    required this.onGradeChanged,
    required this.showGradePills,
    this.grades = Grade.values,
  });

  final Grade grade;
  final ValueChanged<Grade> onGradeChanged;

  final List<Grade> grades;

  final bool showGradePills;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(subjectCatalogProvider);
    final snapshot = ref.watch(learningSnapshotProvider).value;
    final math = ref.watch(practiceSubjectProvider) == Subject.math;

    if (catalog == null) return const LoadingView();

    final points = [
      for (final p in catalog.all)
        if (p.grade == grade) p,
    ];
    final pills = [
      if (grades.length > 1)
        ChapterGradePills(
          grades: grades,
          grade: grade,
          onChanged: onGradeChanged,
        ),
      if (math) const TextbookPill(),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showGradePills && pills.isNotEmpty)
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: HubInsets.of(context).horizontal,
              vertical: AppSpacing.xs,
            ),
            child: Wrap(
              spacing: AppSpacing.m,
              runSpacing: AppSpacing.s,
              children: pills,
            ),
          ),
        Expanded(
          child: HubGrid(
            minCellWidth: AppSizes.hubChapterMinWidth,
            children: [
              for (final point in points)
                _ChapterBlock(
                  point: point,
                  status: snapshot?.statusOf(point.id) ?? KpStatus.notStarted,
                  mastery: snapshot?.masteryOf(point.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChapterBlock extends StatelessWidget {
  const _ChapterBlock({
    required this.point,
    required this.status,
    required this.mastery,
  });

  final KnowledgePoint point;
  final KpStatus status;
  final double? mastery;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final term = point.term == Term.upper
        ? l10n.practiceTermUp
        : l10n.practiceTermDown;
    final sub = [
      '${l10n.gradeLabel(point.grade)}$term',
      point.chapterNumber,
    ].join(' · ');
    return HubBlock(
      hue: status.hue,
      semanticsLabel: '${point.name}，${l10n.kpStatusLabel(status)}',
      onTap: () => context.push(AppRoutes.practiceKp(point.id)),
      builder: (context, inner) {
        final nameStyle = context.textStyles.titleLarge?.copyWith(
          color: HubPalette.onHub,
        );
        final subStyle = context.textStyles.bodyMedium?.copyWith(
          color: HubPalette.onHubSecondary,
        );
        final nameHeight = _textHeight(
          context,
          point.name,
          nameStyle,
          inner.maxWidth,
          2,
        );
        final ring = inner.maxHeight >= AppSizes.masteryRingSmall + nameHeight;
        final chapter =
            ring &&
            inner.maxHeight >=
                AppSizes.masteryRingSmall +
                    nameHeight +
                    _textHeight(context, sub, subStyle, inner.maxWidth, 1);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ring)
                  HubMasteryRing(
                    value: mastery,
                    emptyLabel: l10n.kpStatusNotStarted,
                  ),
                Expanded(
                  child: Align(
                    alignment: ring
                        ? AlignmentDirectional.centerEnd
                        : AlignmentDirectional.centerStart,
                    child: HubPill(
                      icon: status.icon,
                      label: l10n.kpStatusLabel(status),
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Text(
              point.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: nameStyle,
            ),
            if (chapter)
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: subStyle,
              ),
          ],
        );
      },
    );
  }

  static double _textHeight(
    BuildContext context,
    String text,
    TextStyle? style,
    double maxWidth,
    int maxLines,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    final height = painter.height;
    painter.dispose();
    return height;
  }
}
