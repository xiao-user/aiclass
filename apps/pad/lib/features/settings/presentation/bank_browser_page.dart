import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/error/app_exception.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../tutor/tutor.dart';
import '../data/bank_browser_repository.dart';
import 'bank_browser_controller.dart';

/// 题库浏览（开发者选项，docs/product/features/settings.md）：翻网关的题库，
/// 在真机上检查题怎么显示、怎么作答。点一道题，就像拍题识别出来一样开始讲题。
class BankBrowserPage extends ConsumerStatefulWidget {
  const BankBrowserPage({super.key});

  @override
  ConsumerState<BankBrowserPage> createState() => _BankBrowserPageState();
}

class _BankBrowserPageState extends ConsumerState<BankBrowserPage> {
  final _search = TextEditingController();
  bool _opening = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _submitSearch() => ref
      .read(bankFilterProvider.notifier)
      .update((filter) => filter.withText(_search.text.trim()));

  /// 做一件要等一会儿的事（开始讲题、取随机题）：期间盖住页面，出错弹提示。
  Future<void> _guarded(Future<void> Function() action) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await action();
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        context.l10n.errorMessage(AppException.from(error)),
        tone: AppTone.hint,
      );
    }
    if (mounted) setState(() => _opening = false);
  }

  Future<void> _start(Problem problem) async {
    final session = await ref
        .read(tutorSessionRepositoryProvider)
        .create(problem);
    if (mounted) context.go(AppRoutes.tutor(session.id));
  }

  Future<void> _startRandom() async {
    final total = ref.read(bankListingProvider).value?.total ?? 0;
    if (total == 0) return;
    final index = ref.read(bankRandomIndexProvider)(total);
    final page = await ref
        .read(bankBrowserRepositoryProvider)
        .browse(ref.read(bankFilterProvider), offset: index, limit: 1);
    if (page.problems.isNotEmpty) await _start(page.problems.first);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final listing = ref.watch(bankListingProvider);
    return AppScaffold(
      title: Text(l10n.devBank),
      actions: [
        AppIconButton(
          icon: AppIcons.shuffle,
          tooltip: l10n.devBankRandom,
          onPressed: () => _guarded(_startRandom),
        ),
      ],
      body: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Filters(search: _search, onSearch: _submitSearch),
              Expanded(
                child: listing.when(
                  loading: () => const LoadingView(),
                  error: (error, _) => _failure(context, error),
                  data: (data) => _ProblemList(
                    listing: data,
                    onTap: (problem) => _guarded(() => _start(problem)),
                    onMore: ref.read(bankListingProvider.notifier).loadMore,
                  ),
                ),
              ),
            ],
          ),
          if (_opening) const Positioned.fill(child: BusyOverlay()),
        ],
      ),
    );
  }

  Widget _failure(BuildContext context, Object error) {
    final l10n = context.l10n;
    final exception = AppException.from(error);
    // 生产环境的网关不开放这个接口（404）：不是出错，是这里没有题库可翻
    if (exception is ServerException && exception.statusCode == 404) {
      return EmptyView(icon: AppIcons.gateway, title: l10n.devBankClosed);
    }
    return ErrorView(
      message: l10n.errorMessage(exception),
      retryLabel: l10n.commonRetry,
      onRetry: exception.retryable
          ? () => ref.invalidate(bankListingProvider)
          : null,
    );
  }
}

class _Filters extends ConsumerWidget {
  const _Filters({required this.search, required this.onSearch});

  final TextEditingController search;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final filter = ref.watch(bankFilterProvider);
    final controller = ref.read(bankFilterProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.l,
        AppSpacing.s,
        AppSpacing.l,
        AppSpacing.s,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: search,
            hint: l10n.devBankSearchHint,
            onSubmitted: (_) => onSearch(),
            suffix: AppIconButton(
              icon: AppIcons.search,
              tooltip: l10n.devBankSearch,
              onPressed: onSearch,
            ),
          ),
          const SizedBox(height: AppSpacing.s),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final grade in Grade.values)
                AppChip(
                  label: l10n.gradeLabel(grade),
                  selected: filter.grade == grade,
                  onPressed: () => controller.update(
                    (f) => f.withGrade(f.grade == grade ? null : grade),
                  ),
                ),
              for (final type in ProblemType.values)
                AppChip(
                  label: l10n.problemTypeLabel(type),
                  selected: filter.type == type,
                  onPressed: () => controller.update(
                    (f) => f.withType(f.type == type ? null : type),
                  ),
                ),
              AppChip(
                label: l10n.devBankFigureYes,
                selected: filter.figures == true,
                onPressed: () => controller.update(
                  (f) => f.withFigures(f.figures == true ? null : true),
                ),
              ),
              AppChip(
                label: l10n.devBankFigureNo,
                selected: filter.figures == false,
                onPressed: () => controller.update(
                  (f) => f.withFigures(f.figures == false ? null : false),
                ),
              ),
              if (!filter.isDefault)
                AppButton.text(
                  onPressed: () {
                    search.clear();
                    controller.reset();
                  },
                  label: l10n.commonReset,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProblemList extends StatelessWidget {
  const _ProblemList({
    required this.listing,
    required this.onTap,
    required this.onMore,
  });

  final BankListing listing;
  final ValueChanged<Problem> onTap;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (listing.problems.isEmpty) {
      return EmptyView(icon: AppIcons.clearFilter, title: l10n.devBankEmpty);
    }
    final count = listing.problems.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.l),
          child: Text(
            l10n.devBankTotal(listing.total, count),
            style: context.textStyles.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.l,
              AppSpacing.s,
              AppSpacing.l,
              AppSpacing.xxl,
            ),
            itemCount: count + (listing.hasMore ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.m),
            itemBuilder: (context, index) {
              if (index == count) {
                return Align(
                  child: AppButton.secondary(
                    onPressed: listing.loadingMore ? null : onMore,
                    label: listing.loadMoreFailed
                        ? l10n.devBankMoreFailed
                        : l10n.devBankMore,
                  ),
                );
              }
              final problem = listing.problems[index];
              return _ProblemTile(
                problem: problem,
                onTap: () => onTap(problem),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ProblemTile extends StatelessWidget {
  const _ProblemTile({required this.problem, required this.onTap});

  final Problem problem;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProblemView(problem: problem, maxLines: 2),
          const SizedBox(height: AppSpacing.m),
          Wrap(
            spacing: AppSpacing.s,
            runSpacing: AppSpacing.xs,
            children: [
              TagChip(label: problem.id, tone: AppTone.brand),
              if (problem.grade != null)
                TagChip(label: l10n.gradeLabel(problem.grade!)),
              TagChip(label: l10n.problemTypeLabel(problem.type)),
              if (problem.figures.isNotEmpty)
                TagChip(
                  label: l10n.devBankFigureCount(problem.figures.length),
                  tone: AppTone.hint,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
