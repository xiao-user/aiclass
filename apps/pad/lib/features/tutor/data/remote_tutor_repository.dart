import 'package:dio/dio.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/sse.dart';
import '../../../shared/domain/problem.dart';
import '../domain/tutor_protocol.dart';
import '../domain/tutor_repositories.dart';
import '../domain/tutor_session.dart';

/// 连接 AI 网关的讲题服务。接口定义见 docs/tech/ai-protocol.md。
class RemoteTutorRepository implements TutorRepository {
  RemoteTutorRepository({required SseClient sse, required Dio dio})
    : _sse = sse,
      _dio = dio;

  final SseClient _sse;
  final Dio _dio;
  final Map<String, CancelToken> _inFlight = {};

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => _events(sessionId, '/v1/tutor/sessions', {
    'sessionId': sessionId,
    'problem': problem.toJson(),
    'context': context.toJson(),
  });

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
  }) => _events(sessionId, '/v1/tutor/sessions/$sessionId/turns', {
    'input': input.toJson(),
  });

  /// 网关还有这个会话时什么也不做；没有时（重启、缓存过期）按历史输入重建
  /// （ai-protocol.md 4.8）。尽力而为：失败时下一次发送会收到 session_not_found。
  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
  }) async {
    try {
      await _dio.post<void>(
        '/v1/tutor/sessions/$sessionId/restore',
        data: {
          'problem': problem.toJson(),
          'context': context.toJson(),
          'history': [for (final input in history) input.toJson()],
        },
      );
    } on DioException {
      // 恢复失败不拦着学生看已有的对话
    }
  }

  @override
  Future<void> cancel(String sessionId) async {
    _inFlight.remove(sessionId)?.cancel();
    try {
      await _dio.post<void>('/v1/tutor/sessions/$sessionId/cancel');
    } on DioException {
      // 取消是尽力而为，失败不影响学生继续操作
    }
  }

  Stream<TutorEvent> _events(
    String sessionId,
    String path,
    Map<String, dynamic> body,
  ) async* {
    final token = CancelToken();
    _inFlight[sessionId]?.cancel();
    _inFlight[sessionId] = token;
    try {
      await for (final event in _sse.post(
        path,
        body: body,
        cancelToken: token,
      )) {
        yield TutorEvent.fromJson({...event.json, 'event': event.event});
      }
    } on FormatException catch (e) {
      throw ServerException('invalid event payload', cause: e);
    } finally {
      if (identical(_inFlight[sessionId], token)) _inFlight.remove(sessionId);
    }
  }
}
