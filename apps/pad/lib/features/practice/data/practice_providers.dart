import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../learning/learning.dart';
import '../domain/practice_models.dart';
import '../domain/practice_repository.dart';
import '../domain/practice_session.dart';
import '../domain/practice_session_repository.dart';
import 'local_practice_session_repository.dart';
import 'mock/mock_practice_repository.dart';
import 'remote_practice_repository.dart';

final practiceRepositoryProvider = Provider<PracticeRepository>((ref) {
  return switch (ref.watch(serviceModeProvider)) {
    ServiceMode.mock => MockPracticeRepository(),
    ServiceMode.remote => RemotePracticeRepository(
      ref.watch(dioProvider),
      ref.watch(problemImageStoreProvider),
    ),
  };
});

final practiceSessionRepositoryProvider = Provider<PracticeSessionRepository>(
  (ref) => LocalPracticeSessionRepository(ref.watch(appDatabaseProvider)),
);

/// 每个知识点在题库里有多少题（章节页用）。网关换了地址就重新取。
final kpBankStatsProvider = FutureProvider<Map<String, KpBankStat>>((
  ref,
) async {
  final stats = await ref.watch(practiceRepositoryProvider).kpStats();
  return {for (final s in stats) s.kp: s};
});

/// 没做完的那一组：一天之内的才能接着做，更早的作废。
final resumableSessionProvider = FutureProvider.autoDispose<PracticeSession?>((
  ref,
) async {
  final repository = ref.watch(practiceSessionRepositoryProvider);
  final now = ref.read(clockProvider).now();
  final session = await repository.loadCurrent();
  if (session == null) return null;
  final stale = now.difference(session.startedAt) > const Duration(days: 1);
  if (stale || session.isComplete) {
    await repository.clear();
    return null;
  }
  return session;
});

/// 「为你推荐」的几张卡片。每次打开练习页、做完一组、换一组都会重新推。
final recommendationsProvider =
    AsyncNotifierProvider<RecommendationController, List<PracticeSetPlan>>(
      RecommendationController.new,
    );

class RecommendationController extends AsyncNotifier<List<PracticeSetPlan>> {
  /// 「换一组」每天的次数上限，防止一直挑。
  static const maxRerollsPerDay = 5;

  int _seed = 0;
  int _rerolls = 0;
  String? _rerollDay;

  Timer? _debounce;

  /// 学情变了之后隔多久重新推：做一组练习时每答一题学情都变，不能每题都去请求一次。
  static const _refreshDelay = Duration(seconds: 1);

  @override
  Future<List<PracticeSetPlan>> build() {
    // 学情变了（做完一组、讲完一道题、复习）：推荐跟着变，否则首页会一直停在旧的一组上
    ref.listen(learningSnapshotProvider, (previous, next) {
      if (previous?.value == null || !next.hasValue) return; // 第一次读出来不算
      _debounce?.cancel();
      _debounce = Timer(_refreshDelay, () {
        if (ref.mounted) unawaited(refresh());
      });
    });
    ref.onDispose(() => _debounce?.cancel());
    return _load();
  }

  Future<List<PracticeSetPlan>> _load() async {
    // await 之后页面可能已经不在了，依赖先取好
    final repository = ref.read(practiceRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final service = await servicePromise;
    final snapshot = await service.snapshot();
    final seen = await service.seenProblemIds();
    // 新学生（没有任何证据）先摸底；有了证据，一张混合的，加一张挑战的
    final kinds = snapshot.isEmpty
        ? const [PracticeSetKind.diagnostic]
        : const [PracticeSetKind.mixed, PracticeSetKind.challenge];
    return repository.recommend(
      RecommendQuery.from(snapshot, seen: seen, kinds: kinds, seed: _seed),
    );
  }

  bool canReroll(DateTime now) {
    _resetDayIfNeeded(now);
    return _rerolls < maxRerollsPerDay;
  }

  /// 「换一组」：换一批题或换一种成分。
  Future<void> reroll() async {
    final now = ref.read(clockProvider).now();
    if (!canReroll(now)) return;
    _rerolls++;
    _seed++;
    await refresh(showLoading: true);
  }

  /// 学情变了（做完一组、讲完一道题）：重新推，但不换种子，所以结果只因学情而变。
  /// 默认不闪加载状态：旧的卡片先留着，新的到了再换。
  Future<void> refresh({bool showLoading = false}) async {
    if (showLoading) state = const AsyncLoading();
    final next = await AsyncValue.guard(_load);
    if (ref.mounted) state = next;
  }

  void _resetDayIfNeeded(DateTime now) {
    final today = now.dateKey;
    if (_rerollDay != today) {
      _rerollDay = today;
      _rerolls = 0;
    }
  }
}
