import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/data/learning_memory_access.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/domain/enums.dart';
import '../../learning/learning.dart';
import '../../mistakes/mistakes.dart';
import '../domain/ask_models.dart';
import '../domain/ask_repository.dart';
import 'mock/mock_ask_repository.dart';
import 'remote_ask_repository.dart';

final askRepositoryProvider = Provider<AskRepository>((ref) {
  return switch (ref.watch(serviceModeProvider)) {
    ServiceMode.mock => MockAskRepository(),
    ServiceMode.remote => RemoteAskRepository(
      sse: ref.watch(sseClientProvider),
      dio: ref.watch(dioProvider),
      headers: ref.watch(learningMemoryAccessProvider)?.headers,
    ),
  };
});

/// 开始答疑时带给网关的学情快照（ai-protocol.md 4.12）：有作答证据的章、错题概要。
///
/// 一个会话里取一次、冻结；只有知识点编号和数，没有题目文字、作答原文、个人信息。
/// 学情读不出来时退回只有年级和教材的快照，不阻止学生提问。
final askContextProvider = FutureProvider<AskContext>((ref) async {
  final profile = ref.read(currentProfileProvider);
  final base = AskContext(
    grade: profile?.grade ?? Grade.grade7,
    textbook: profile?.textbook ?? TextbookEdition.pep,
  );
  try {
    final snapshot = await (await ref.read(learningServiceProvider.future))
        .snapshot();
    final mistakes = await ref.read(mistakeRepositoryProvider).getAll();
    final byKp = <String, ({int count, Map<String, int> causes})>{};
    for (final entry in mistakes) {
      if (!entry.isActive) continue;
      final kp = entry.primaryKnowledgePoint;
      if (kp.isEmpty) continue;
      final current = byKp[kp] ?? (count: 0, causes: <String, int>{});
      final cause = entry.errorCause?.name;
      byKp[kp] = (
        count: current.count + 1,
        causes: cause == null
            ? current.causes
            : {...current.causes, cause: (current.causes[cause] ?? 0) + 1},
      );
    }
    return base.copyWith(
      knowledgeStates: [
        for (final m in snapshot.forRequest(limit: 31, subject: Subject.math))
          AskKnowledgeState(
            knowledgePointId: m.kpId,
            mastery: m.mastery,
            evidenceCount: m.n,
            status: _statusName(snapshot.statusOf(m.kpId)),
          ),
      ],
      mistakes: [
        for (final entry in byKp.entries)
          AskMistakeSummary(
            knowledgePointId: entry.key,
            count: entry.value.count,
            causes: entry.value.causes,
          ),
      ],
    );
  } on Object {
    return base;
  }
});

/// 协议里的状态写成 snake_case，和图谱上的颜色一一对应（04 第 4 节）。
String _statusName(KpStatus status) => switch (status) {
  KpStatus.notStarted => 'not_started',
  KpStatus.learning => 'learning',
  KpStatus.solid => 'solid',
  KpStatus.mastered => 'mastered',
  KpStatus.dueReview => 'due_review',
  KpStatus.stuck => 'stuck',
};
