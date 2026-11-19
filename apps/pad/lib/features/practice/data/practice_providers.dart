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

final adaptivePracticeProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment('ADAPTIVE_PRACTICE'),
);

final practiceSessionRepositoryProvider = Provider<PracticeSessionRepository>(
  (ref) => LocalPracticeSessionRepository(ref.watch(appDatabaseProvider)),
);

final kpBankStatsProvider = FutureProvider<Map<String, KpBankStat>>((
  ref,
) async {
  final stats = await ref.watch(practiceRepositoryProvider).kpStats();
  return {for (final s in stats) s.kp: s};
});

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

final practiceDailyStoreProvider = Provider<SettingsStore<PracticeDailyCounts>>(
  (ref) => SettingsStore(
    database: ref.watch(appDatabaseProvider),
    key: 'practice_daily',
    fromJson: PracticeDailyCounts.fromJson,
    toJson: (value) => value.toJson(),
    defaults: const PracticeDailyCounts(),
  ),
);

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
      return const PracticeDailyCounts();
    }
  }

  Future<PracticeDailyCounts> countReroll() =>
      _update((counts, today) => counts.countReroll(today));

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
    final next = change(state.requireValue, today);
    state = AsyncData(next);
    try {
      await store.save(next);
    } on Object {
      // The current attempt count remains available in memory.
    }
    return next;
  }
}

final practiceQuotaProvider = Provider<PracticeQuota>((ref) {
  final counts = ref.watch(practiceDailyCountsProvider).value;
  final limit = ref.watch(
    parentSettingsProvider.select((p) => p.dailySetLimit),
  );
  final today = ref.watch(clockProvider).now().dateKey;
  return PracticeQuota(limit: limit, done: counts?.forDay(today).sets ?? 0);
});

final recommendationsProvider =
    AsyncNotifierProvider<RecommendationController, List<PracticeSetPlan>>(
      RecommendationController.new,
    );

class RecommendationController extends AsyncNotifier<List<PracticeSetPlan>> {
  static const maxRerollsPerDay = 5;

  Timer? _debounce;

  static const _refreshDelay = Duration(seconds: 1);

  @override
  Future<List<PracticeSetPlan>> build() async {
    ref.listen(learningSnapshotProvider, (previous, next) {
      if (previous?.value == null || !next.hasValue) return;
      _debounce?.cancel();
      _debounce = Timer(_refreshDelay, () {
        if (ref.mounted) unawaited(refresh());
      });
    });
    ref.onDispose(() => _debounce?.cancel());
    ref.watch(practiceSubjectProvider);
    await ref.read(practiceDailyCountsProvider.future);
    if (!ref.mounted) return const [];
    return _load();
  }

  static const diagnosisWindow = Duration(days: 7);

  Future<List<PracticeSetPlan>> _load() async {
    final repository = ref.read(practiceRepositoryProvider);
    final servicePromise = ref.read(learningServiceProvider.future);
    final mistakesPromise = ref.read(mistakeRepositoryProvider).getAll();
    final catalogPromise = ref.read(knowledgeCatalogProvider.future);
    final subject = ref.read(practiceSubjectProvider);
    final now = ref.read(clockProvider).now();
    final seed = _rerollsToday(now);
    final service = await servicePromise;
    final snapshot = await service.snapshot();
    final seen = await service.seenProblemIds();
    final wrong = subject == Subject.math
        ? const <String>[]
        : await service.wrongProblemIds(subject: subject);
    final kinds = subject == Subject.math && snapshot.isEmptyFor(Subject.math)
        ? const [PracticeSetKind.diagnostic]
        : const [PracticeSetKind.mixed, PracticeSetKind.challenge];
    final target = subject == Subject.math
        ? _diagnosisTarget(await mistakesPromise, now)
        : null;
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

  Future<void> reroll() async {
    final now = ref.read(clockProvider).now();
    if (!canReroll(now)) return;
    final counter = ref.read(practiceDailyCountsProvider.notifier);
    await counter.countReroll();
    if (!ref.mounted) return;
    await refresh(showLoading: true);
  }

  Future<void> refresh({bool showLoading = false}) async {
    if (showLoading) state = const AsyncLoading();
    final next = await AsyncValue.guard(_load);
    if (ref.mounted) state = next;
  }
}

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
