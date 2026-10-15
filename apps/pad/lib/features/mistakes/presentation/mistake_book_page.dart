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
import 'mistake_detail_view.dart';

/// 错题本（docs/product/features/mistakes.md）。横屏列表 + 详情双栏，竖屏点击进入详情页。
class MistakeBookPage extends ConsumerWidget {
  const MistakeBookPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final all = ref.watch(allMistakesProvider);
    final filtered = ref.watch(filteredMistakesProvider);
    final selectedId = ref.watch(selectedMistakeIdProvider);
    final wide = context.windowSize.atLeastExpanded;

    Widget body;
    if (filtered == null) {
      body = all.hasError
          ? ErrorView(message: l10n.errorMessage(all.error!))
          : const LoadingView();
    } else if ((all.value ?? const []).isEmpty) {
      body = EmptyView(
        icon: AppIcons.mistakes,
        title: l10n.mistakesEmptyTitle,
        message: l10n.mistakesEmptyMessage,
        actionLabel: l10n.homeCaptureTitle,
        onAction: () => context.push(AppRoutes.capture),
      );
    } else {
      final list = _MistakeList(
        entries: filtered,
        selectedId: wide ? selectedId : null,
        onTap: (entry) {
          if (wide) {
            ref.read(selectedMistakeIdProvider.notifier).select(entry.id);
          } else {
            context.push(AppRoutes.mistake(entry.id));
          }
        },
      );
      body = wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: MediaQuery.sizeOf(context).width * 0.38,
                  child: list,
                ),
                const AppDivider(vertical: true),
                Expanded(
                  child: selectedId == null
                      ? EmptyView(
                          icon: AppIcons.tap,
                          title: l10n.mistakesSelectHint,
                        )
                      : MistakeDetailView(
                          key: ValueKey(selectedId),
                          mistakeId: selectedId,
                          onDeleted: () => ref
                              .read(selectedMistakeIdProvider.notifier)
                              .select(null),
                        ),
                ),
              ],
            )
          : list;
    }

    return AppScaffold(title: Text(l10n.mistakesTitle), body: body);
  }
}

class _MistakeList extends ConsumerStatefulWidget {
  const _MistakeList({
    required this.entries,
    required this.selectedId,
    required this.onTap,
  });

  final List<MistakeEntry> entries;
  final String? selectedId;
  final ValueChanged<MistakeEntry> onTap;

  @override
  ConsumerState<_MistakeList> createState() => _MistakeListState();
}

class _MistakeListState extends ConsumerState<_MistakeList> {
  /// 已经画出来过的错题：入场动画只做一次，往回滚动再看到时不重播。
  final _shown = <String>{};

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = widget.entries;
    final now = ref.watch(clockProvider).now();
    final due = [
      for (final e
          in ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
        if (e.isDue(now)) e,
    ].length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (due > 0) _DueBanner(count: due),
        const _FilterBar(),
        Expanded(
          child: entries.isEmpty
              ? EmptyView(
                  icon: AppIcons.clearFilter,
                  title: l10n.mistakesNoMatch,
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.l,
                    AppSpacing.s,
                    AppSpacing.l,
                    AppSpacing.xxl,
                  ),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.m),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    // 最前面的几张错开升起；每张只在第一次画出来时动
                    final play =
                        _shown.add(entry.id) && index < AppStagger.maxSteps;
                    return StaggerIn(
                      key: ValueKey(entry.id),
                      index: index,
                      play: play,
                      child: MistakeListTile(
                        entry: entry,
                        selected: entry.id == widget.selectedId,
                        onTap: () => widget.onTap(entry),
                      ),
                    );
                  },
                ),
        ),
      ],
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
        tone: AppTone.hint,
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
  const _FilterBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final filter = ref.watch(mistakeFilterProvider);
    final controller = ref.read(mistakeFilterProvider.notifier);
    final catalog = ref.watch(knowledgeCatalogProvider).value;
    final all = ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[];
    final now = ref.watch(clockProvider).now();
    final knowledgeIds = {for (final e in all) ...e.knowledgePointIds}.toList();
    // 每个状态块上的数量：按当前的错因、知识点算，点了之后列表里就是这么多
    int countOf(MistakeStatusFilter status) =>
        filter.copyWith(status: status).apply(all, now).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.s,
        AppSpacing.l,
        0,
      ),
      child: Wrap(
        spacing: AppSpacing.s,
        runSpacing: AppSpacing.s,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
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
          ProblemView(problem: entry.problem, maxLines: 2),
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
                ),
              if (entry.status == MistakeStatus.mastered)
                TagChip(
                  label: l10n.mistakesStatusMastered,
                  icon: AppIcons.check,
                  tone: AppTone.success,
                )
              else
                TagChip(
                  label: entry.needsEnrichment
                      ? l10n.mistakesPendingAnswer
                      : l10n.dueLabel(entry.review.dueAt, now),
                  icon: AppIcons.review,
                  tone: entry.isDue(now) ? AppTone.hint : AppTone.neutral,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
