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
import 'local_learning_repository.dart';

final learningRepositoryProvider = Provider<LearningRepository>(
  (ref) => LocalLearningRepository(ref.watch(appDatabaseProvider)),
);

/// 知识点之间的前置关系图（来自内置目录）。
final kpGraphProvider = FutureProvider<KpGraph>((ref) async {
  final catalog = await ref.watch(knowledgeCatalogProvider.future);
  return KpGraph(catalog.all);
});

/// 当前学生的年级；还没建档案时按七年级算（引导页之前不会用到）。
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

/// 整张图谱上的学情，数据一变就更新。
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

/// 练习和图谱当前看的科目（两个页面共用，存在偏好设置里，默认数学；docs/product/features/subjects.md）。
final practiceSubjectProvider = Provider<Subject>(
  (ref) => ref.watch(preferencesProvider.select((p) => p.practiceSubject)),
);

/// 切换当前科目（练习页、图谱的科目弹层用）。
Future<void> setPracticeSubject(WidgetRef ref, Subject subject) => ref
    .read(preferencesProvider.notifier)
    .update((p) => p.copyWith(practiceSubject: subject));

/// 当前科目的目录（教材顺序）；总目录还没加载好时是 null。按科目显示的地方（练习「按章节」、图谱）用它。
/// 同步取：换科目的那一帧拿到的就是新科目的目录，不会先闪一下旧的。
final subjectCatalogProvider = Provider<KnowledgeCatalog?>((ref) {
  final subject = ref.watch(practiceSubjectProvider);
  return ref.watch(knowledgeCatalogProvider).value?.ofSubject(subject);
});

/// 学生能选的科目：这个年级和更低年级学过的，数学在最前。目录没加载好时只有数学。
final availableSubjectsProvider = Provider<List<Subject>>((ref) {
  final grade = ref.watch(studentGradeProvider);
  final catalog = ref.watch(knowledgeCatalogProvider).value;
  return catalog?.subjectsFor(grade) ?? const [Subject.math];
});

/// 知识点编号 → 名字（目录还没加载好时先显示编号）。
final kpNameProvider = Provider<String Function(String id)>((ref) {
  final catalog = ref.watch(knowledgeCatalogProvider).value;
  return (id) => catalog?.nameOf(id) ?? id;
});
