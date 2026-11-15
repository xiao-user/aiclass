import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/utils/clock.dart';
import '../../../shared/data/learning_memory_access.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/demo/demo_content.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/history/conversation_store.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../domain/tutor_protocol.dart';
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
      headers: ref.watch(learningMemoryAccessProvider)?.headers,
    ),
  };
});

/// 学生选中一道题、还没点"开始讲题"时调用：让网关先备课（失败也不影响讲题）。
/// 其他功能（拍题）通过它使用讲题模块，不直接碰数据层。
final prepareTutorProvider = Provider<void Function(Problem, [Grade?])>((ref) {
  final tutor = ref.watch(tutorRepositoryProvider);
  final buildContext = ref.watch(tutorContextProvider);
  return (problem, [grade]) => unawaited(() async {
    try {
      final context = await buildContext(problem);
      final effective = grade == null
          ? context
          : context.copyWith(grade: grade);
      await tutor.prepare(
        problem: problem,
        grade: effective.grade,
        context: effective,
      );
    } on Object {
      // Best effort: preparing must never interrupt practice or opening a tutor.
    }
  }());
});

final tutorContextProvider = Provider<Future<TutorContext> Function(Problem)>((
  ref,
) {
  return (problem) async {
    final profile = ref.read(currentProfileProvider);
    final base = TutorContext(
      teachingPolicyVersion: 1,
      grade: profile?.grade ?? Grade.grade7,
      textbook: profile?.textbook ?? TextbookEdition.pep,
      hintStrictness: ref.read(parentSettingsProvider).hintStrictness,
    );
    if (profile == null) return base;
    final learning = ref.read(learningServiceProvider.future);
    final mistakes = ref.read(mistakeRepositoryProvider);
    try {
      final snapshot = await (await learning).snapshot();
      final relevant = <String>{
        ...problem.knowledgePointIds,
        for (final kp in problem.knowledgePointIds)
          ...snapshot.graph.ancestors(kp),
      };
      if (relevant.isEmpty) {
        relevant.addAll(
          snapshot
              .forRequest(limit: 12, subject: Subject.math)
              .map((m) => m.kpId),
        );
      }
      final known = relevant.where(snapshot.hasEvidence).take(12).toList();
      final all = await mistakes.getAll();
      final related =
          all.where((e) => e.knowledgePointIds.any(relevant.contains)).toList()
            ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return base.copyWith(
        knowledgeStates: [
          for (final kp in known)
            TutorKnowledgeState(
              knowledgePointId: kp,
              mastery: snapshot.masteryOf(kp)!,
              evidenceCount: snapshot.evidenceOf(kp),
            ),
        ],
        weakKnowledgePointIds: known
            .where(
              (kp) =>
                  snapshot.evidenceOf(kp) >= 2 && snapshot.masteryOf(kp)! < 0.6,
            )
            .toList(),
        recentErrorCauses: related
            .map((e) => e.errorCause)
            .whereType<ErrorCause>()
            .toSet()
            .take(5)
            .toList(),
      );
    } on Object {
      // 学情读取失败不能阻止学生开始讲题。
      return base;
    }
  };
});

final tutorSessionRepositoryProvider = Provider<TutorSessionRepository>(
  (ref) => LocalTutorSessionRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(clockProvider),
    binding: ref.watch(conversationBindingProvider),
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
