import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/demo/demo_content.dart';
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
