import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/enums.dart';
import '../domain/kp_graph.dart';
import '../domain/learning_repository.dart';
import '../domain/learning_service.dart';
import '../domain/learning_snapshot.dart';
import 'learning_sync_journal.dart';
import 'local_learning_repository.dart';

final learningSyncJournalProvider = Provider<LearningSyncJournal>(
  (ref) => LearningSyncJournal(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  ),
);

final learningRepositoryProvider = Provider<LearningRepository>(
  (ref) => LocalLearningRepository(
    ref.watch(appDatabaseProvider),
    sync: ref.watch(learningSyncJournalProvider),
  ),
);

final kpGraphProvider = FutureProvider<KpGraph>((ref) async {
  final catalog = await ref.watch(knowledgeCatalogProvider.future);
  return KpGraph(catalog.all);
});

final studentGradeProvider = Provider<Grade>(
  (ref) =>
      ref.watch(currentProfileProvider.select((p) => p?.grade)) ?? Grade.grade7,
);

final learningServiceProvider = FutureProvider<LearningService>((ref) async {
  final repository = ref.watch(learningRepositoryProvider);
  final grade = ref.watch(studentGradeProvider);
  final clock = ref.watch(clockProvider);
  final graph = await ref.watch(kpGraphProvider.future);
  return LearningService(
    repository: repository,
    graph: graph,
    grade: grade,
    now: clock.now,
  );
});

final learningSnapshotProvider = StreamProvider<LearningSnapshot>((ref) async* {
  final repository = ref.watch(learningRepositoryProvider);
  final grade = ref.watch(studentGradeProvider);
  final clock = ref.watch(clockProvider);
  final graph = await ref.watch(kpGraphProvider.future);
  await for (final mastery in repository.watchMastery()) {
    yield LearningSnapshot(
      mastery: mastery,
      graph: graph,
      grade: grade,
      now: clock.now(),
    );
  }
});

final practiceSubjectProvider = Provider<Subject>(
  (ref) => ref.watch(preferencesProvider.select((p) => p.practiceSubject)),
);

Future<void> setPracticeSubject(WidgetRef ref, Subject subject) => ref
    .read(preferencesProvider.notifier)
    .update((p) => p.copyWith(practiceSubject: subject));

final subjectCatalogProvider = Provider<KnowledgeCatalog?>((ref) {
  final subject = ref.watch(practiceSubjectProvider);
  return ref.watch(knowledgeCatalogProvider).value?.ofSubject(subject);
});

final availableSubjectsProvider = Provider<List<Subject>>((ref) {
  final grade = ref.watch(studentGradeProvider);
  final catalog = ref.watch(knowledgeCatalogProvider).value;
  return catalog?.subjectsFor(grade) ?? const [Subject.math];
});

final kpNameProvider = Provider<String Function(String id)>((ref) {
  final catalog = ref.watch(knowledgeCatalogProvider).value;
  return (id) => catalog?.nameOf(id) ?? id;
});
