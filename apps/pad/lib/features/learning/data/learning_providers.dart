import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/knowledge_catalog.dart';
import '../../../shared/data/profile_repository.dart';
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

/// 知识点编号 → 名字（目录还没加载好时先显示编号）。
final kpNameProvider = Provider<String Function(String id)>((ref) {
  final catalog = ref.watch(knowledgeCatalogProvider).value;
  return (id) => catalog?.nameOf(id) ?? id;
});
