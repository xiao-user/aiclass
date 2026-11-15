import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/app_routes.dart';
import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/domain/enums.dart';
import '../../../../shared/domain/knowledge_point.dart';
import '../../../learning/learning.dart';

/// 年级胶囊（这一科有的年级，数学是七 / 八 / 九年级）：「按章节」用它切年级。
/// expanded 及以上放在顶带右边（竖向让给块），更窄的窗口放在舞台上面一行（[ChapterBlocks.showGradePills]）。
/// 只有一个年级的科目（化学）不放。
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

/// 「按教材目录」胶囊：进入按教材的册、章、节找知识点的页面（功能区，`/practice/textbook`）。
/// 放在年级胶囊旁边：expanded 及以上在顶带里，更窄的窗口和年级胶囊同一行。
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

/// 「按章节」：当前科目、当前年级的每一章（别的科目是单元）都是一个块（掌握度环 + 章名 + 状态）；点进去是
/// 这一章的练习和细则。一屏装得下（数学七年级 12 章；最多的是英语七年级 18 个单元），不滚动。
/// 年级由练习页管（切页签再回来还在）。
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

  /// 当前科目有的年级（年级胶囊列这些）。
  final List<Grade> grades;

  /// 年级胶囊和「按教材目录」要不要在舞台上面单独放一行（窗口窄于 expanded）；否则它们在顶带里，这里不放。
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
        // 按块的高度取舍，放不下的先去章号、再去环，不会溢出（文字占多高是量出来的，不是估的）：
        // 环 + 章名放得下才放环；再放得下一行小字才放章号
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
                // 状态胶囊拿环以外的全部宽度、靠右（没有环时靠左），不会被截成"有…"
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

  /// 一段文字在 [maxWidth] 宽里排成最多 [maxLines] 行有多高（样式和字号缩放与下面的 `Text` 一致）。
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
