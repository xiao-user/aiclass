import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/widgets/problem_snippet.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_entry.dart';
import '../domain/mistake_filter.dart';
import 'mistake_book_controller.dart';

/// 错题本（枢纽页，docs/product/features/mistakes.md、06-hub-style.md 第 4.4 节）：
/// 待复习（主推，整页唯一的行动胶囊）+ 全部 / 按知识点 / 按错因 / 已掌握 / 最近错题几个块。
/// 一屏装得下，不滚动；点块进入错题列表（功能区：列表 + 详情，带上对应的筛选）或复习。
class MistakeHubPage extends ConsumerWidget {
  const MistakeHubPage({super.key});

  /// 设好筛选再进入错题列表。
  void _open(BuildContext context, WidgetRef ref, MistakeFilter filter) {
    ref.read(mistakeFilterProvider.notifier).update((_) => filter);
    ref.read(selectedMistakeIdProvider.notifier).select(null);
    context.push(AppRoutes.mistakeList);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(allMistakesProvider);
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final now = ref.watch(clockProvider).now();
    final entries = all.value ?? const <MistakeEntry>[];

    final Widget stage;
    if (all.value == null) {
      stage = all.hasError
          ? ErrorView(message: l10n.errorMessage(all.error!))
          : const LoadingView();
    } else if (entries.isEmpty) {
      stage = EmptyView(
        icon: AppIcons.mistakes,
        title: l10n.mistakesEmptyTitle,
        message: l10n.mistakesEmptyMessage,
        actionLabel: l10n.homeCaptureTitle,
        onAction: () => context.push(AppRoutes.capture),
      );
    } else {
      final active = [
        for (final e in entries)
          if (e.isActive) e,
      ];
      final due = active.where((e) => e.isDue(now)).length;
      final mastered = entries.length - active.length;
      final weekStart = now.startOfWeek;
      final added = entries
          .where((e) => !e.createdAt.isBefore(weekStart))
          .length;
      final knowledge = _top(active.map((e) => e.primaryKnowledgePoint));
      final causes = _top(active.map((e) => e.errorCause?.name ?? ''));
      final minutes = (due * 50 / 60).ceil();

      stage = HubMosaic(
        hero: HubHeroBlock(
          hue: due > 0 ? HubHue.amber : HubHue.green,
          tag: HubPill(
            icon: due > 0 ? AppIcons.review : AppIcons.done,
            label: l10n.mistakesFilterDue,
          ),
          title: due > 0
              ? l10n.mistakesDueBanner(due)
              : l10n.reviewAllDoneTitle,
          body: due > 0
              ? l10n.reviewEstimate(minutes)
              : l10n.reviewAllDoneMessage,
          art: const AssetSlot(ArtSlots.homeReview),
          semanticsLabel: due > 0
              ? '${l10n.mistakesDueBanner(due)}，${l10n.reviewStart}'
              : l10n.reviewAllDoneTitle,
          onTap: due > 0 ? () => context.push(AppRoutes.reviewSession) : null,
          actions: due > 0 ? HubActionPill(label: l10n.reviewStart) : null,
        ),
        blocks: [
          HubBlock(
            hue: HubHue.coral,
            icon: AppIcons.mistakes,
            title: l10n.mistakesHubAll,
            subtitle: l10n.mistakesHubTotal(entries.length, added),
            art: const AssetSlot(ArtSlots.homeMistakes),
            onTap: () => _open(context, ref, const MistakeFilter()),
          ),
          if (knowledge.isNotEmpty)
            HubBlock(
              hue: HubHue.violet,
              semanticsLabel: l10n.mistakesHubByKnowledge,
              builder: (context, inner) => _TopRows(
                icon: AppIcons.knowledge,
                title: l10n.mistakesHubByKnowledge,
                rows: [
                  for (final (id, count) in knowledge)
                    (
                      l10n.mistakesHubRow(catalog?.nameOf(id) ?? id, count),
                      () => _open(
                        context,
                        ref,
                        MistakeFilter(knowledgePointId: id),
                      ),
                    ),
                ],
              ),
            ),
          if (causes.isNotEmpty)
            HubBlock(
              hue: HubHue.blue,
              semanticsLabel: l10n.mistakesHubByCause,
              builder: (context, inner) => _TopRows(
                icon: AppIcons.thinking,
                title: l10n.mistakesHubByCause,
                rows: [
                  for (final (name, count) in causes)
                    (
                      l10n.mistakesHubRow(
                        l10n.errorCauseLabel(ErrorCause.values.byName(name)),
                        count,
                      ),
                      () => _open(
                        context,
                        ref,
                        MistakeFilter(cause: ErrorCause.values.byName(name)),
                      ),
                    ),
                ],
              ),
            ),
          if (mastered > 0)
            HubBlock(
              hue: HubHue.green,
              icon: AppIcons.trophy,
              title: l10n.mistakesFilterMastered,
              subtitle: l10n.mistakesHubMasteredBody(mastered),
              onTap: () => _open(
                context,
                ref,
                const MistakeFilter(status: MistakeStatusFilter.mastered),
              ),
            ),
          if (active.isNotEmpty)
            HubBlock(
              hue: HubHue.indigo,
              semanticsLabel: l10n.mistakesHubRecent,
              onTap: () => context.push(AppRoutes.mistake(active.first.id)),
              builder: (context, inner) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HubBlockHeader(
                    icon: AppIcons.calendar,
                    title: l10n.mistakesHubRecent,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Expanded(
                    child: ProblemSnippet(
                      problem: active.first.problem,
                      maxLines: 3,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Column(
      children: [
        HubTopBar(
          title: l10n.mistakesTitle,
          trailing: [
            if (entries.isNotEmpty && !context.windowSize.isCompact)
              HubPill(
                glass: true,
                icon: AppIcons.mistakes,
                label: l10n.mistakesHubTotal(
                  entries.length,
                  entries
                      .where((e) => !e.createdAt.isBefore(now.startOfWeek))
                      .length,
                ),
              ),
          ],
        ),
        Expanded(child: stage),
      ],
    );
  }

  /// 出现次数最多的前三个（空字符串不算）：返回 (值, 次数)，次数多的在前。
  List<(String, int)> _top(Iterable<String> values) {
    final counts = <String, int>{};
    for (final v in values) {
      if (v.isEmpty) continue;
      counts[v] = (counts[v] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in sorted.take(3)) (e.key, e.value)];
  }
}

/// 块里的几行"名字 · 题数"：每行是一个小按钮，点进去是带这个筛选的错题列表；
/// 按块剩下的高度放几行。
class _TopRows extends StatelessWidget {
  const _TopRows({required this.icon, required this.title, required this.rows});

  final IconData icon;
  final String title;
  final List<(String, VoidCallback)> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HubBlockHeader(icon: icon, title: title),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // 每行是 48 的触控高度
              final fit = (constraints.maxHeight / AppSizes.minTouchTarget)
                  .floor()
                  .clamp(0, rows.length);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (final (label, onTap) in rows.take(fit))
                    HubPill(label: label, onTap: onTap),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
