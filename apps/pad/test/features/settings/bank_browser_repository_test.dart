import 'dart:convert';
import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/settings/data/bank_browser_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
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

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

RemoteBankBrowserRepository _repository(_Network network) =>
    RemoteBankBrowserRepository(
      Dio(BaseOptions(baseUrl: 'http://gateway'))..httpClientAdapter = network,
    );

void main() {
  test('把筛选条件、翻页参数发给网关，并按识题结果的格式读出题目', () async {
    final network = _Network(
      (_) => _json({
        'total': 268,
        'problems': [
          {
            'id': 'cmm-4078',
            'subject': 'math',
            'grade': 'grade8',
            'type': 'choice',
            'stem': r'如图，在 $\triangle ABC$ 中',
            'options': [
              {'key': 'a', 'text': r'$6$'},
              {'key': 'b', 'text': r'$8$'},
            ],
            'figures': [
              {
                'id': 'fig1',
                'url': '/v1/problems/figures/cmm-5755.jpg',
                'caption': '图1',
              },
            ],
            'knowledgePointIds': ['m8a-triangle'],
            'bankHit': true,
          },
        ],
      }),
    );

    final page = await _repository(network).browse(
      const BankFilter(
        grade: Grade.grade8,
        type: ProblemType.choice,
        figures: true,
        text: ' cmm-4078 ',
      ),
      offset: 30,
      limit: 30,
    );

    final request = network.requests.single;
    expect(request.method, 'GET');
    expect(request.path, '/v1/problems/bank');
    expect(request.queryParameters, {
      'grade': 'grade8',
      'type': 'choice',
      'figures': true,
      'q': 'cmm-4078',
      'offset': 30,
      'limit': 30,
    });
    expect(page.total, 268);
    final problem = page.problems.single;
    expect(problem.id, 'cmm-4078');
    expect(problem.grade, Grade.grade8);
    expect(problem.type, ProblemType.choice);
    expect(problem.bankHit, isTrue);
    expect(problem.options.map((o) => o.key), ['a', 'b']);
    expect(problem.figures.single.url, '/v1/problems/figures/cmm-5755.jpg');
  });

  test('没有筛选条件时只带翻页参数', () async {
    final network = _Network(
      (_) => _json({'total': 0, 'problems': <Object>[]}),
    );
    final page = await _repository(network)
        .browse(const BankFilter(), limit: 1);
    expect(network.requests.single.queryParameters, {'offset': 0, 'limit': 1});
    expect(page.total, 0);
    expect(page.problems, isEmpty);
  });

  test('网关不开放（正式环境 404）、令牌不对、断网，都转成应用内的异常', () async {
    Future<Object> failure(_Network network) async {
      try {
        await _repository(network).browse(const BankFilter(), limit: 30);
      } on AppException catch (error) {
        return error;
      }
      fail('应该抛出 AppException');
    }

    final closed = await failure(
      _Network(
        (_) => _json({
          'error': {'code': 'not_found', 'message': 'not found'},
        }, 404),
      ),
    );
    expect(closed, isA<ServerException>());
    expect((closed as ServerException).statusCode, 404);

    expect(
      await failure(_Network((_) => _json({'error': <String, Object>{}}, 401))),
      isA<UnauthorizedException>(),
    );
    expect(
      await failure(
        _Network(
          (options) => throw DioException.connectionError(
            requestOptions: options,
            reason: 'offline',
          ),
        ),
      ),
      isA<NetworkException>(),
    );
  });

  test('筛选条件按值比较，默认条件就是没有任何筛选', () {
    expect(const BankFilter(), const BankFilter());
    expect(const BankFilter().isDefault, isTrue);
    final changed = const BankFilter()
        .withGrade(Grade.grade7)
        .withType(ProblemType.fill)
        .withFigures(false)
        .withText('x');
    expect(changed.isDefault, isFalse);
    expect(
      changed,
      const BankFilter(
        grade: Grade.grade7,
        type: ProblemType.fill,
        figures: false,
        text: 'x',
      ),
    );
    expect(
      changed.withGrade(null).withType(null).withFigures(null).withText(''),
      const BankFilter(),
    );
  });
}
