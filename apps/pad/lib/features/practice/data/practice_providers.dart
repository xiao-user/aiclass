import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/settings_store.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../domain/practice_daily_counts.dart';
import '../domain/practice_models.dart';
import '../domain/practice_quota.dart';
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

/// AI 精准学第一版的逐题模式（「练这个细则」一道一道推）：编译参数 `ADAPTIVE_PRACTICE=true` 才开，默认关
/// （docs/tech/adaptive-practice.md 第 12 节）。网关那边还要 `PRACTICE_POLICY=v2`，没开时照旧推一组。
final adaptivePracticeProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('ADAPTIVE_PRACTICE'),
);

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

/// 练习的当天计数存在 `settings` 里（键 `practice_daily`）。
final practiceDailyStoreProvider = Provider<SettingsStore<PracticeDailyCounts>>(
  (ref) => SettingsStore(
    database: ref.watch(appDatabaseProvider),
    key: 'practice_daily',
    fromJson: PracticeDailyCounts.fromJson,
    toJson: (value) => value.toJson(),
    defaults: const PracticeDailyCounts(),
  ),
);

/// 「换一组」和「做完一组」的当天计数。内存里的是唯一的一份、每次变化立刻存盘，
/// 所以推荐和做题两个地方同时在数也不会互相覆盖。
final practiceDailyCountsProvider =
    AsyncNotifierProvider<PracticeDailyCountsController, PracticeDailyCounts>(
      PracticeDailyCountsController.new,
    );

class PracticeDailyCountsController extends AsyncNotifier<PracticeDailyCounts> {
  @override
  Future<PracticeDailyCounts> build() async {
    final store = ref.read(practiceDailyStoreProvider);
    try {
      return await store.load();
    } on Object {
      // 读不懂的旧数据：当作今天还没数过，不让它卡住练习
      return const PracticeDailyCounts();
    }
  }

  /// 今天又换了一次「换一组」。返回数完之后的计数。
  Future<PracticeDailyCounts> countReroll() =>
      _update((counts, today) => counts.countReroll(today));

  /// 今天又做完了一组。返回数完之后的计数。
  Future<PracticeDailyCounts> countSet() =>
      _update((counts, today) => counts.countSet(today));

  Future<PracticeDailyCounts> _update(
    PracticeDailyCounts Function(PracticeDailyCounts counts, String today)
    change,
  ) async {
    final store = ref.read(practiceDailyStoreProvider);
    final today = ref.read(clockProvider).now().dateKey;
    if (!state.hasValue) await future;
    if (!ref.mounted) return const PracticeDailyCounts();
    // 到这里之前都是同步的：内存里的数立刻变，连着点两下也不会漏数
    final next = change(state.requireValue, today);
    state = AsyncData(next);
    try {
      await store.save(next);
    } on Object {
      // 存盘失败不影响练习：这次打开 App 期间的数仍然是对的
    }
    return next;
  }
}

/// 今天的练习额度：家长设的"每天最多练几组" × 今天做完了几组。两边谁变了都马上跟着变。
final practiceQuotaProvider = Provider<PracticeQuota>((ref) {
  final counts = ref.watch(practiceDailyCountsProvider).value;
  final limit = ref.watch(
    parentSettingsProvider.select((p) => p.dailySetLimit),
  );
  final today = ref.watch(clockProvider).now().dateKey;
  return PracticeQuota(limit: limit, done: counts?.forDay(today).sets ?? 0);
});

/// 「为你推荐」的几张卡片。每次打开练习页、做完一组、换一组都会重新推。
final recommendationsProvider =
    AsyncNotifierProvider<RecommendationController, List<PracticeSetPlan>>(
      RecommendationController.new,
    );

class RecommendationController extends AsyncNotifier<List<PracticeSetPlan>> {
  /// 「换一组」每天的次数上限，防止一直挑。
  static const maxRerollsPerDay = 5;

  Timer? _debounce;

  /// 学情变了之后隔多久重新推：做一组练习时每答一题学情都变，不能每题都去请求一次。
  static const _refreshDelay = Duration(seconds: 1);

  @override
  Future<List<PracticeSetPlan>> build() async {
    // 学情变了（做完一组、讲完一道题、复习）：推荐跟着变，否则首页会一直停在旧的一组上
    ref.listen(learningSnapshotProvider, (previous, next) {
      if (previous?.value == null || !next.hasValue) return; // 第一次读出来不算
      _debounce?.cancel();
      _debounce = Timer(_refreshDelay, () {
        if (ref.mounted) unawaited(refresh());
      });
    });
    ref.onDispose(() => _debounce?.cancel());
    // 换了科目就重新推（练习页和图谱共用当前科目）
    ref.watch(practiceSubjectProvider);
    // 今天换过几次是存盘的：先读出来，次数上限和换法（种子）才能接上重新打开之前的
    await ref.read(practiceDailyCountsProvider.future);
    if (!ref.mounted) return const [];
    return _load();
  }

  /// 讲题确认的误解在错题里保留多久：过了这几天就不再为它专门推一组。
  static const diagnosisWindow = Duration(days: 7);

  Future<List<PracticeSetPlan>> _load() async {
    // await 之后页面可能已经不在了，依赖先取好
    final repository = ref.read(practiceRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final mistakesPromise = ref.read(mistakeRepositoryProvider).getAll();
    final catalogPromise = ref.read(knowledgeCatalogProvider.future);
    final subject = ref.read(practiceSubjectProvider);
    final now = ref.read(clockProvider).now();
    // 今天换了几次，就是换法的种子：重新打开 App 看到的还是上次换出来的那一组
    final seed = _rerollsToday(now);
    final service = await servicePromise;
    final snapshot = await service.snapshot();
    final seen = await service.seenProblemIds();
    // 别的科目跟着薄弱点推、出题（multi-subject.md 6.5）：带上最近做错、还没做对的题
    final wrong = subject == Subject.math
        ? const <String>[]
        : await service.wrongProblemIds(subject: subject);
    // 数学：新学生（数学没有任何证据）先摸底；有了证据，一张混合的，加一张挑战的。
    // 别的科目的题是网关现出的，题池一开始很少：只要混合的和挑战的
    final kinds = subject == Subject.math && snapshot.isEmptyFor(Subject.math)
        ? const [PracticeSetKind.diagnostic]
        : const [PracticeSetKind.mixed, PracticeSetKind.challenge];
    // 讲题确认的误解只有数学有
    final target = subject == Subject.math
        ? _diagnosisTarget(await mistakesPromise, now)
        : null;
    // 上次的误解：按细分知识点选一组（和「练这个细则」同一条选题路径），换一组也换它的题
    final targeted = target == null
        ? null
        : repository.recommend(
            RecommendQuery.from(
              snapshot,
              seen: seen,
              kinds: const [PracticeSetKind.chapter],
              kp: target.kp,
              skill: target.skill,
              seed: seed,
            ),
          );
    final sets = await repository.recommend(
      RecommendQuery.from(
        snapshot,
        seen: seen,
        subject: subject,
        kinds: kinds,
        seed: seed,
        wrong: wrong,
      ),
    );
    if (subject != Subject.math && sets.isEmpty) {
      // 这一科的题池还是空的：先请网关出当前这一章的题（预先出，不等结果）
      final kp = currentChapter(
        (await catalogPromise).ofSubject(subject).all,
        grade: snapshot.grade,
        term: termOfMonth(now.month),
        mastered: (kp) => snapshot.statusOf(kp) == KpStatus.mastered,
      );
      if (kp != null) {
        unawaited(
          repository
              .generate(
                GenerateQuery.from(
                  snapshot,
                  subject: subject,
                  kp: kp,
                  seen: seen,
                  wrong: wrong,
                ),
              )
              .then<void>((_) {}, onError: (Object _) {}),
        );
      }
    }
    final plan = targeted == null ? null : (await targeted).firstOrNull;
    // 这一章没有题标着这个细则时网关不给 skill：不出这一组，退回原来的推荐
    if (plan == null || target == null || plan.skill != target.skill) {
      return sets;
    }
    return [
      plan.copyWith(
        reasons: [
          PlanReason(
            code: ReasonCode.diagnosis,
            kp: target.kp,
            skill: target.skill,
            text: target.diagnosis,
          ),
          ...plan.reasons,
        ],
      ),
      ...sets,
    ];
  }

  /// 最近一条能用来推题的误解：7 天内讲题确认过、这句话还在、错题还没掌握。
  _DiagnosisTarget? _diagnosisTarget(
    List<MistakeEntry> mistakes,
    DateTime now,
  ) {
    for (final entry in mistakes) {
      final skill = entry.focusSkill;
      final diagnosis = entry.diagnosis?.trim();
      if (!entry.isActive ||
          skill == null ||
          skill.isEmpty ||
          diagnosis == null ||
          diagnosis.isEmpty) {
        continue;
      }
      if (now.difference(entry.createdAt) > diagnosisWindow) continue;
      // 网关保证细则属于这道题的章级知识点；按前缀取回它属于哪一章
      final kp = entry.knowledgePointIds
          .where((id) => skill.startsWith('$id.'))
          .firstOrNull;
      if (kp == null) continue;
      return _DiagnosisTarget(skill: skill, kp: kp, diagnosis: diagnosis);
    }
    return null;
  }

  int _rerollsToday(DateTime now) =>
      ref
          .read(practiceDailyCountsProvider)
          .value
          ?.forDay(now.dateKey)
          .rerolls ??
      0;

  bool canReroll(DateTime now) => _rerollsToday(now) < maxRerollsPerDay;

  /// 「换一组」：换一批题或换一种成分。
  Future<void> reroll() async {
    final now = ref.read(clockProvider).now();
    if (!canReroll(now)) return;
    final counter = ref.read(practiceDailyCountsProvider.notifier);
    await counter.countReroll();
    if (!ref.mounted) return;
    await refresh(showLoading: true);
  }

  /// 学情变了（做完一组、讲完一道题）：重新推，但不换种子，所以结果只因学情而变。
  /// 默认不闪加载状态：旧的卡片先留着，新的到了再换。
  Future<void> refresh({bool showLoading = false}) async {
    if (showLoading) state = const AsyncLoading();
    final next = await AsyncValue.guard(_load);
    if (ref.mounted) state = next;
  }
}

/// 错题里留下的一条误解：练哪个细则、属于哪一章、那句话怎么写进理由。
class _DiagnosisTarget {
  const _DiagnosisTarget({
    required this.skill,
    required this.kp,
    required this.diagnosis,
  });

  final String skill;
  final String kp;
  final String diagnosis;
}
