import 'package:dio/dio.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/sse.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../domain/ask_models.dart';
import '../domain/ask_repository.dart';

/// 连接 AI 网关的答疑服务（docs/tech/ai-protocol.md 4.12）。事件和讲题相同。
class RemoteAskRepository implements AskRepository {
  RemoteAskRepository({required this._sse, required this._dio, this.headers});

  final Future<Map<String, dynamic>> Function()? headers;

  final SseClient _sse;
  final Dio _dio;
  final Map<String, CancelToken> _inFlight = {};

  @override
  Future<bool> restore({
    required String sessionId,
    required String question,
    required AskContext context,
    required List<StudentInput> history,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/v1/ask/sessions/$sessionId/status',
      options: Options(headers: await headers?.call()),
    );
    return response.data?['available'] == true &&
        response.data?['closed'] == false;
  }

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) => _events(sessionId, '/v1/ask/sessions', {
    'sessionId': sessionId,
    'question': question,
    'context': context.toJson(),
  });

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => _events(sessionId, '/v1/ask/sessions/$sessionId/turns', {
    'input': input.toJson(),
    'eventId': ?eventId,
  });

  @override
  Future<void> cancel(String sessionId) async {
    _inFlight.remove(sessionId)?.cancel();
    try {
      await _dio.post<void>(
        '/v1/ask/sessions/$sessionId/cancel',
        options: Options(headers: await headers?.call()),
      );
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
