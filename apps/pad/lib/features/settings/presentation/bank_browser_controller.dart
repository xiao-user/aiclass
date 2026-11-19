import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/domain/problem.dart';
import '../data/bank_browser_repository.dart';

final bankFilterProvider =
    NotifierProvider.autoDispose<BankFilterController, BankFilter>(
      BankFilterController.new,
    );

class BankFilterController extends Notifier<BankFilter> {
  @override
  BankFilter build() => const BankFilter();

  void update(BankFilter Function(BankFilter filter) change) =>
      state = change(state);

  void reset() => state = const BankFilter();
}

class BankListing {
  const BankListing({
    required this.total,
    required this.problems,
    this.loadingMore = false,
    this.loadMoreFailed = false,
  });

  final int total;
  final List<Problem> problems;
  final bool loadingMore;
  final bool loadMoreFailed;

  bool get hasMore => problems.length < total;

  BankListing copyWith({bool? loadingMore, bool? loadMoreFailed}) =>
      BankListing(
        total: total,
        problems: problems,
        loadingMore: loadingMore ?? this.loadingMore,
        loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      );
}

final bankListingProvider =
    AsyncNotifierProvider.autoDispose<BankListingController, BankListing>(
      BankListingController.new,
    );

class BankListingController extends AsyncNotifier<BankListing> {
  static const pageSize = 30;

  @override
  Future<BankListing> build() async {
    final filter = ref.watch(bankFilterProvider);
    final repository = ref.watch(bankBrowserRepositoryProvider);
    final page = await repository.browse(filter, limit: pageSize);
    return BankListing(total: page.total, problems: page.problems);
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.loadingMore || !current.hasMore) return;
    final filter = ref.read(bankFilterProvider);
    final repository = ref.read(bankBrowserRepositoryProvider);
    state = AsyncData(
      current.copyWith(loadingMore: true, loadMoreFailed: false),
    );
    try {
      final page = await repository.browse(
        filter,
        offset: current.problems.length,
        limit: pageSize,
      );
      if (!ref.mounted || ref.read(bankFilterProvider) != filter) return;
      state = AsyncData(
        BankListing(
          total: page.total,
          problems: [...current.problems, ...page.problems],
        ),
      );
    } on Object {
      if (!ref.mounted || ref.read(bankFilterProvider) != filter) return;
      state = AsyncData(
        current.copyWith(loadingMore: false, loadMoreFailed: true),
      );
    }
  }
}

final bankRandomIndexProvider = Provider<int Function(int n)>((ref) {
  final random = Random();
  return random.nextInt;
});
