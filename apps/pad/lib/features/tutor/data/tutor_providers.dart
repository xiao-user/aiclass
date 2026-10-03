import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/demo/demo_content.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../domain/tutor_repositories.dart';
import '../domain/tutor_session.dart';
import 'local_tutor_session_repository.dart';
import 'mock/mock_tutor_repository.dart';
import 'remote_tutor_repository.dart';

final tutorRepositoryProvider = Provider<TutorRepository>((ref) {
  return switch (ref.watch(serviceModeProvider)) {
    ServiceMode.mock => MockTutorRepository(
      loadDemo: () => ref.read(demoContentProvider.future),
      clock: ref.watch(clockProvider),
    ),
    ServiceMode.remote => RemoteTutorRepository(
      sse: ref.watch(sseClientProvider),
      dio: ref.watch(dioProvider),
    ),
  };
});

/// 学生选中一道题、还没点"开始讲题"时调用：让网关先备课（失败也不影响讲题）。
/// 其他功能（拍题）通过它使用讲题模块，不直接碰数据层。
final prepareTutorProvider = Provider<void Function(Problem, Grade)>((ref) {
  final tutor = ref.watch(tutorRepositoryProvider);
  return (problem, grade) =>
      unawaited(tutor.prepare(problem: problem, grade: grade));
});

final tutorSessionRepositoryProvider = Provider<TutorSessionRepository>(
  (ref) => LocalTutorSessionRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
  ),
);

/// 最近的讲题会话（首页"继续上次"、家长周报使用）。
final recentSessionsProvider = StreamProvider<List<TutorSession>>(
  (ref) => ref.watch(tutorSessionRepositoryProvider).watchRecent(),
);

/// 最近一个可以继续的讲题会话。
final resumableSessionProvider = Provider<TutorSession?>((ref) {
  final sessions = ref.watch(recentSessionsProvider).value ?? const [];
  return sessions.where((s) => s.isResumable).firstOrNull;
});
