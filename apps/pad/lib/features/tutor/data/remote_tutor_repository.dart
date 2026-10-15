import 'package:dio/dio.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/sse.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';
import '../domain/tutor_protocol.dart';
import '../domain/tutor_repositories.dart';
import '../domain/tutor_session.dart';

/// 连接 AI 网关的讲题服务。接口定义见 docs/tech/ai-protocol.md。
class RemoteTutorRepository implements TutorRepository {
  RemoteTutorRepository({required this._sse, required this._dio, this.headers});

  final Future<Map<String, dynamic>> Function()? headers;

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
    String? eventId,
  }) => _events(sessionId, '/v1/tutor/sessions/$sessionId/turns', {
    'input': input.toJson(),
    'eventId': ?eventId,
  });

  /// 网关还有这个会话时什么也不做；没有时（重启、缓存过期）按历史输入重建
  /// （ai-protocol.md 4.8）。尽力而为：失败时下一次发送会收到 session_not_found。
  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {
    try {
      await _dio.post<void>(
        '/v1/tutor/sessions/$sessionId/restore',
        options: Options(headers: await headers?.call()),
        data: {
          'problem': problem.toJson(),
          'context': context.toJson(),
          'history': [for (final input in history) input.toJson()],
          'conversation': [
            for (final message in conversation) message.toJson(),
          ],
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
      await _dio.post<void>(
        '/v1/tutor/sessions/$sessionId/cancel',
        options: Options(headers: await headers?.call()),
      );
    } on DioException {
      // 取消是尽力而为，失败不影响学生继续操作
    }
  }

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {
    try {
      await _dio.post<void>(
        '/v1/problems/prepare',
        options: Options(headers: await headers?.call()),
        data: {
          'problem': problem.toJson(),
          'context': context?.toJson() ?? {'grade': grade.name},
        },
      );
    } on DioException {
      // 预热是锦上添花：被限流、断网都不用管，开始讲题时网关会自己备课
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
        headers: await headers?.call(),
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
