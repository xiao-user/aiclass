import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/clock.dart';
import '../data/mistake_providers.dart';
import '../domain/mistake_entry.dart';
import '../domain/mistake_filter.dart';

final mistakeFilterProvider =
    NotifierProvider<MistakeFilterController, MistakeFilter>(
      MistakeFilterController.new,
    );

class MistakeFilterController extends Notifier<MistakeFilter> {
  @override
  MistakeFilter build() => const MistakeFilter();

  void update(MistakeFilter Function(MistakeFilter) change) =>
      state = change(state);

  void reset() => state = const MistakeFilter();
}

/// 横屏双栏时右侧显示的错题。
final selectedMistakeIdProvider =
    NotifierProvider<SelectedMistakeController, String?>(
      SelectedMistakeController.new,
    );

class SelectedMistakeController extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? id) => state = id;
}

/// 筛选后的错题；为 null 表示还在加载。
final filteredMistakesProvider = Provider<List<MistakeEntry>?>((ref) {
  final all = ref.watch(allMistakesProvider).value;
  if (all == null) return null;
  final filter = ref.watch(mistakeFilterProvider);
  return filter.apply(all, ref.watch(clockProvider).now());
});
