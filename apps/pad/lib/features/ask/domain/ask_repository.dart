import '../../tutor/domain/tutor_protocol.dart';
import 'ask_models.dart';

/// 与 AI 答疑服务的交互（docs/tech/ai-protocol.md 4.12）。实现：远程网关（SSE）与模拟服务。
///
/// 事件和讲题完全相同（[TutorEvent]），所以界面复用讲题的事件组装和对话区。
abstract interface class AskRepository {
  Future<bool> restore({
    required String sessionId,
    required String question,
    required AskContext context,
    required List<StudentInput> history,
  });

  /// 开始答疑，返回第一轮 AI 回复的事件流。
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  });

  /// 发送学生输入；eventId 使用学生消息 ID，重试沿用，避免重复处理。
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  });

  /// 停止正在生成的回复。
  Future<void> cancel(String sessionId);
}
