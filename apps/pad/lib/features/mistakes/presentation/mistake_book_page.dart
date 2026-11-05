import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/utils/clock.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/widgets/problem_view.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_entry.dart';
import '../domain/mistake_filter.dart';
import 'mistake_book_controller.dart';

/// 错题陈列：按日期或知识点分组，居中网格，整卡进入详情。
class MistakeBookPage extends ConsumerWidget {
  const MistakeBookPage({super.key, this.subject});
  final Subject? subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(allMistakesProvider);
    final filtered = ref.watch(filteredMistakesProvider);
    final scoped = all.value
        ?.where((e) => subject == null || e.problem.subject == subject)
        .toList();
    final entries = filtered
        ?.where((e) => subject == null || e.problem.subject == subject)
        .toList();
    final Widget body;
    if (entries == null || scoped == null) {
      body = all.hasError
          ? ErrorView(message: l10n.errorMessage(all.error!))
          : const LoadingView();
    } else {
      body = _MistakeList(
        entries: entries,
        all: scoped,
        subject: subject,
        onTap: (entry, order) {
          context.push(AppRoutes.mistake(entry.id), extra: order);
        },
      );
    }
    return AppScaffold(
      title: Text(
        subject == null ? l10n.mistakesHubAll : l10n.subjectLabel(subject!),
      ),
      body: body,
    );
  }
}

class _MistakeList extends ConsumerStatefulWidget {
  const _MistakeList({
    required this.entries,
    required this.all,
    required this.subject,
    required this.onTap,
  });
  final List<MistakeEntry> entries, all;
  final Subject? subject;
  final void Function(MistakeEntry, List<String>) onTap;
  @override
  ConsumerState<_MistakeList> createState() => _MistakeListState();
}

class _MistakeListState extends ConsumerState<_MistakeList> {
  final _shown = <String>{};
  bool _byKnowledge = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final sorted = [...widget.entries]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final groups = <String, List<MistakeEntry>>{};
    for (final entry in sorted) {
      final date = entry.createdAt;
      final key = _byKnowledge
          ? entry.primaryKnowledgePoint
          : DateTime(date.year, date.month, date.day).toIso8601String();
      groups.putIfAbsent(key, () => []).add(entry);
    }
    // 全科复习提示仅在未限定科目的列表显示（此时 all 就是全部错题），
    // 避免在空科目展示其他科目的复习；限定了科目就不用数。
    final now = ref.watch(clockProvider).now();
    final due = widget.subject == null
        ? widget.all.where((e) => e.isDue(now)).length
        : 0;
    final insets = HubInsets.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = (constraints.maxWidth - insets.horizontal * 2).clamp(
          0.0,
          AppSizes.mistakeContentWidth,
        );
        final columns =
            ((width + insets.gap) /
                    (context.scaled(AppSizes.mistakeCardMinWidth) + insets.gap))
                .floor()
                .clamp(1, 3);
        final orderOf = {
          for (var i = 0; i < sorted.length; i++) sorted[i].id: i,
        };
        final cellWidth = (width - (columns - 1) * insets.gap) / columns;
        final groupPadding = {
          for (final group in groups.entries)
            group.key:
                (columns - group.value.length.clamp(1, columns)) *
                (cellWidth + insets.gap) /
                2,
        };
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: CustomScrollView(
              key: PageStorageKey(
                'mistakes-${widget.subject?.name}-$_byKnowledge',
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: insets.top,
                      bottom: AppSpacing.l,
                    ),
                    child: Align(
                      child: AppSegmented<bool>(
                        segments: [
                          AppSegment(value: false, label: l10n.mistakesHubAll),
                          AppSegment(
                            value: true,
                            label: l10n.mistakesKnowledgeGroups,
                          ),
                        ],
                        selected: _byKnowledge,
                        onChanged: (value) =>
                            setState(() => _byKnowledge = value),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _FilterBar(subject: widget.subject, all: widget.all),
                ),
                if (due > 0) SliverToBoxAdapter(child: _DueBanner(count: due)),
                if (sorted.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyView(
                      icon: AppIcons.mistakes,
                      title: widget.all.isEmpty
                          ? widget.subject == null
                                ? l10n.mistakesEmptyTitle
                                : l10n.mistakesSubjectEmpty
                          : l10n.mistakesNoMatch,
                      message: widget.all.isEmpty
                          ? l10n.mistakesEmptyMessage
                          : null,
                      actionLabel: widget.all.isEmpty
                          ? l10n.homeCaptureTitle
                          : null,
                      onAction: widget.all.isEmpty
                          ? () => context.push(AppRoutes.capture)
                          : null,
                    ),
                  ),
                for (final group in groups.entries) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        groupPadding[group.key]!,
                        AppSpacing.xl,
                        groupPadding[group.key]!,
                        AppSpacing.m,
                      ),
                      child: Text(
                        _byKnowledge
                            ? (group.key.isEmpty
                                  ? l10n.mistakesUnclassified
                                  : catalog?.nameOf(group.key) ?? group.key)
                            : l10n.shortDate(group.value.first.createdAt),
                        style: context.textStyles.titleSmall?.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(
                      horizontal: groupPadding[group.key]!,
                    ),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: group.value.length.clamp(1, columns),
                        mainAxisSpacing: insets.gap,
                        crossAxisSpacing: insets.gap,
                        mainAxisExtent: context.scaled(
                          AppSizes.mistakeCardHeight,
                        ),
                      ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final entry = group.value[index];
                        final order = orderOf[entry.id]!;
                        return StaggerIn(
                          key: ValueKey(entry.id),
                          index: order,
                          play:
                              _shown.add(entry.id) &&
                              order < AppStagger.maxSteps,
                          child: MistakeListTile(
                            entry: entry,
                            onTap: () => widget.onTap(entry, [
                              for (final group in groups.values)
                                for (final item in group) item.id,
                            ]),
                          ),
                        );
                      }, childCount: group.value.length),
                    ),
                  ),
                ],
                SliverToBoxAdapter(child: SizedBox(height: insets.bottom)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 有错题到了复习时间：列表最上面一条提示，点「开始复习」进入复习。
class _DueBanner extends StatelessWidget {
  const _DueBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.s,
        AppSpacing.l,
        AppSpacing.s,
      ),
      child: AppCard(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.l,
          vertical: AppSpacing.m,
        ),
        child: Row(
          children: [
            const Icon(AppIcons.review),
            const SizedBox(width: AppSpacing.m),
            Expanded(
              child: Text(
                l10n.mistakesDueBanner(count),
                style: context.textStyles.titleSmall,
              ),
            ),
            const SizedBox(width: AppSpacing.s),
            AppButton.secondary(
              size: AppButtonSize.small,
              icon: AppIcons.play,
              label: l10n.reviewStart,
              onPressed: () => context.push(AppRoutes.reviewSession),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.subject, required this.all});
  final Subject? subject;
  final List<MistakeEntry> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final filter = ref.watch(mistakeFilterProvider);
    final controller = ref.read(mistakeFilterProvider.notifier);
    final catalog = ref.watch(knowledgeCatalogProvider).value;

    final now = ref.watch(clockProvider).now();
    final knowledgeIds = {for (final e in all) ...e.knowledgePointIds}.toList();
    // 每个状态块上的数量：按当前的错因、知识点算，点了之后列表里就是这么多（一遍扫完）
    final counts = filter.statusCounts(all, now);
    int countOf(MistakeStatusFilter status) => switch (status) {
      MistakeStatusFilter.all => counts.all,
      MistakeStatusFilter.due => counts.due,
      MistakeStatusFilter.mastered => counts.mastered,
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.s),
      child: Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          AppSelect<Subject?>(
            label: l10n.mistakesSubject,
            value: subject,
            triggerBuilder: (context, label, onTap) => AppTouchHeight(
              child: AppChip(
                label: label,
                onPressed: onTap,
                trailing: const Icon(AppIcons.expandMore, size: AppIconSizes.s),
              ),
            ),
            items: [
              AppSelectItem(value: null, label: l10n.mistakesAllSubjects),
              for (final s in Subject.values)
                AppSelectItem(value: s, label: l10n.subjectLabel(s)),
            ],
            // replace 复用页面 key：沿用同一个页面，不重播转场，分组方式和已升起的卡片都留着
            onChanged: (value) {
              controller.reset();
              context.replace(
                value == null
                    ? AppRoutes.mistakeList
                    : AppRoutes.mistakesForSubject(value.name),
              );
            },
          ),
          for (final (status, label) in [
            (MistakeStatusFilter.all, l10n.mistakesFilterAll),
            (MistakeStatusFilter.due, l10n.mistakesFilterDue),
            (MistakeStatusFilter.mastered, l10n.mistakesFilterMastered),
          ])
            AppChip(
              label: l10n.mistakesFilterWithCount(label, countOf(status)),
              selected: filter.status == status,
              onPressed: () =>
                  controller.update((f) => f.copyWith(status: status)),
            ),
          AppMenuButton<ErrorCause?>(
            tooltip: l10n.mistakesFilterCause,
            onSelected: (cause) =>
                controller.update((f) => f.copyWith(cause: cause)),
            items: [
              AppMenuItem(value: null, label: l10n.mistakesFilterAllCauses),
              for (final cause in ErrorCause.values)
                AppMenuItem(value: cause, label: l10n.errorCauseLabel(cause)),
            ],
            child: AppChip(
              icon: AppIcons.thinking,
              label: filter.cause == null
                  ? l10n.mistakesFilterCause
                  : l10n.errorCauseLabel(filter.cause!),
              trailing: const Icon(AppIcons.expandMore, size: AppIconSizes.s),
            ),
          ),
          if (knowledgeIds.isNotEmpty)
            AppMenuButton<String?>(
              tooltip: l10n.mistakesFilterKnowledge,
              onSelected: (id) =>
                  controller.update((f) => f.copyWith(knowledgePointId: id)),
              items: [
                AppMenuItem(
                  value: null,
                  label: l10n.mistakesFilterAllKnowledge,
                ),
                for (final id in knowledgeIds)
                  AppMenuItem(value: id, label: catalog?.nameOf(id) ?? id),
              ],
              child: AppChip(
                icon: AppIcons.knowledge,
                label: filter.knowledgePointId == null
                    ? l10n.mistakesFilterKnowledge
                    : catalog?.nameOf(filter.knowledgePointId!) ?? '',
                trailing: const Icon(AppIcons.expandMore, size: AppIconSizes.s),
              ),
            ),
          if (!filter.isDefault)
            AppButton.text(
              onPressed: controller.reset,
              label: l10n.commonReset,
            ),
        ],
      ),
    );
  }
}

class MistakeListTile extends ConsumerWidget {
  const MistakeListTile({
    super.key,
    required this.entry,
    required this.onTap,
    this.selected = false,
  });

  final MistakeEntry entry;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final now = ref.watch(clockProvider).now();
    return AppCard(
      onTap: onTap,
      selected: selected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRect(
              child: ProblemView(problem: entry.problem, maxLines: 6),
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.xs,
            children: [
              for (final id in entry.knowledgePointIds.take(2))
                TagChip(label: catalog?.nameOf(id) ?? id),
              if (entry.errorCause != null)
                TagChip(
                  label: l10n.errorCauseLabel(entry.errorCause!),
                  tone: AppTone.corrective,
                  subtle: true,
                ),
              if (entry.status == MistakeStatus.mastered)
                TagChip(
                  label: l10n.mistakesStatusMastered,
                  icon: AppIcons.check,
                  tone: AppTone.success,
                  subtle: true,
                )
              else
                TagChip(
                  label: entry.needsEnrichment
                      ? l10n.mistakesPendingAnswer
                      : l10n.dueLabel(entry.review.dueAt, now),
                  icon: AppIcons.review,
                  tone: entry.isDue(now) ? AppTone.hint : AppTone.neutral,
                  subtle: true,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
