import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../../../shared/ink/ink_models.dart';
import 'tutor_protocol.dart';
import 'tutor_session.dart';

/// 与 AI 讲题服务的交互。实现：远程网关（SSE）与模拟服务。
abstract interface class TutorRepository {
  /// 从题目直接看板书，不先启动一对一，不创建本地讲题/学习结果记录。
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  });

  /// 开始讲题，返回第一轮 AI 回复的事件流。
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  });

  /// 发送学生输入；eventId 使用学生消息 ID，重试沿用，避免重复判题和推进。
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  });

  /// 恢复本地保存的会话（App 重启后）。远程网关自己保存会话状态，可为空操作。
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  });

  /// 停止正在生成的回复。
  Future<void> cancel(String sessionId);

  /// 学生选中一道题、还没点"开始讲题"时，让网关先备课（ai-protocol.md「备课预热」）：
  /// 开始讲题时通常已经备好，不用等。尽力而为，失败不影响讲题；模拟服务不需要备课。
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  });
}

/// 讲题会话的本地存储。
abstract interface class TutorSessionRepository {
  Future<TutorSession> create(Problem problem);

  Future<TutorSession?> get(String id);

  Future<void> save(TutorSession session);

  /// 最近的会话，按开始时间倒序。
  Stream<List<TutorSession>> watchRecent({int limit = 30});

  Future<List<TutorSession>> startedSince(DateTime since);

  Future<List<InkStroke>> loadScratch(String sessionId);

  Future<void> saveScratch(String sessionId, List<InkStroke> strokes);
}
