import 'dart:convert';
import 'dart:typed_data';

import 'package:aiclass_pad/core/network/sse.dart';
import 'package:aiclass_pad/features/tutor/data/remote_tutor_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Network implements HttpClientAdapter {
  _Network(this.respond);

  final ResponseBody Function(RequestOptions options) respond;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

RemoteTutorRepository _repository(_Network network) {
  final dio = Dio(BaseOptions(baseUrl: 'http://gateway'))
    ..httpClientAdapter = network;
  return RemoteTutorRepository(sse: SseClient(dio), dio: dio);
}

const _problem = Problem(id: 'prb_1', stem: r'解方程：$2x+3=11$。');

void main() {
  test('备课预热：把题目和年级发给网关（ai-protocol.md「备课预热」）', () async {
    final network = _Network((_) => ResponseBody.fromString('', 202));
    await _repository(network).prepare(problem: _problem, grade: Grade.grade8);

    final request = network.requests.single;
    expect(request.method, 'POST');
    expect(request.path, '/v1/problems/prepare');
    final body = request.data as Map<String, dynamic>;
    expect((body['problem'] as Map<String, dynamic>)['id'], 'prb_1');
    expect(body['context'], {'grade': 'grade8'});
    expect(jsonEncode(body), isNot(contains('answer')));
  });

  test('预热失败（被限流、服务出错、断网）不影响讲题，不抛错', () async {
    for (final status in [429, 500, 401]) {
      final network = _Network((_) => ResponseBody.fromString('{}', status));
      await _repository(network)
          .prepare(problem: _problem, grade: Grade.grade7);
      expect(network.requests, hasLength(1));
    }
    final offline = _Network(
      (options) => throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      ),
    );
    await _repository(offline).prepare(problem: _problem, grade: Grade.grade7);
  });
}
