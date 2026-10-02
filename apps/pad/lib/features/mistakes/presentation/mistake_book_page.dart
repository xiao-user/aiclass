import 'package:flutter/material.dart';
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
        icon: Icons.menu_book_outlined,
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
                const VerticalDivider(width: 1),
                Expanded(
                  child: selectedId == null
                      ? EmptyView(
                          icon: Icons.touch_app_outlined,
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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.mistakesTitle)),
      body: body,
    );
  }
}

class _MistakeList extends ConsumerWidget {
  const _MistakeList({
    required this.entries,
    required this.selectedId,
    required this.onTap,
  });

  final List<MistakeEntry> entries;
  final String? selectedId;
  final ValueChanged<MistakeEntry> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FilterBar(),
        Expanded(
          child: entries.isEmpty
              ? EmptyView(
                  icon: Icons.filter_alt_off_outlined,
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
                    return MistakeListTile(
                      entry: entry,
                      selected: entry.id == selectedId,
                      onTap: () => onTap(entry),
                    );
                  },
                ),
        ),
      ],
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
    final knowledgeIds = {
      for (final e
          in ref.watch(allMistakesProvider).value ?? const <MistakeEntry>[])
        ...e.knowledgePointIds,
    }.toList();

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
            ChoiceChip(
              label: Text(label),
              selected: filter.status == status,
              onSelected: (_) =>
                  controller.update((f) => f.copyWith(status: status)),
            ),
          // PopupMenuButton 把 null 值当作"取消"，所以"全部"用 -1 / 空字符串表示
          AppMenuButton<int>(
            tooltip: l10n.mistakesFilterCause,
            onSelected: (index) => controller.update(
              (f) => f.copyWith(
                cause: index < 0 ? null : ErrorCause.values[index],
              ),
            ),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: -1,
                child: Text(l10n.mistakesFilterAllCauses),
              ),
              for (final cause in ErrorCause.values)
                PopupMenuItem(
                  value: cause.index,
                  child: Text(l10n.errorCauseLabel(cause)),
                ),
            ],
            child: Chip(
              avatar: const Icon(Icons.psychology_alt_outlined),
              label: Text(
                filter.cause == null
                    ? l10n.mistakesFilterCause
                    : l10n.errorCauseLabel(filter.cause!),
              ),
            ),
          ),
          if (knowledgeIds.isNotEmpty)
            AppMenuButton<String>(
              tooltip: l10n.mistakesFilterKnowledge,
              onSelected: (id) => controller.update(
                (f) => f.copyWith(knowledgePointId: id.isEmpty ? null : id),
              ),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: '',
                  child: Text(l10n.mistakesFilterAllKnowledge),
                ),
                for (final id in knowledgeIds)
                  PopupMenuItem(
                    value: id,
                    child: Text(catalog?.nameOf(id) ?? id),
                  ),
              ],
              child: Chip(
                avatar: const Icon(Icons.account_tree_outlined),
                label: Text(
                  filter.knowledgePointId == null
                      ? l10n.mistakesFilterKnowledge
                      : catalog?.nameOf(filter.knowledgePointId!) ?? '',
                ),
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
                  icon: Icons.check_rounded,
                  tone: AppTone.success,
                )
              else
                TagChip(
                  label: l10n.dueLabel(entry.review.dueAt, now),
                  icon: Icons.event_repeat_rounded,
                  tone: entry.isDue(now) ? AppTone.hint : AppTone.neutral,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
