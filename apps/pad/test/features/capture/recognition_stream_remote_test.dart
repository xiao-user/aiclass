import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_event.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recognition_event_test.dart' as f;
import 'recognition_stream_mock_test.dart' show testImage;

class StreamGateway implements HttpClientAdapter {
  final routes = <String, Future<ResponseBody> Function()>{};
  final requests = <RequestOptions>[];
  final cancelled = <String>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    unawaited(
      cancelFuture?.then((_) {
        cancelled.add(options.path);
      }),
    );
    if (requestStream != null) {
      await requestStream.drain<void>();
    }
    return routes[options.path]?.call() ?? ResponseBody.fromString('{}', 404);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody sseBody(String data) {
  // 每一字节一块：覆盖 data:、CRLF 和中文 UTF-8 的中间边界。
  final bytes = utf8.encode(data.replaceAll('\n', '\r\n'));
  return ResponseBody(
    Stream.fromIterable([
      for (final b in bytes) Uint8List.fromList([b]),
    ]),
    200,
    headers: {
      Headers.contentTypeHeader: ['text/event-stream'],
    },
  );
}

String frames(List<Map<String, dynamic>> events) =>
    ': ping\n\n${events.map((e) => 'event: ${e['event']}\ndata: ${jsonEncode(e)}\n\n').join()}';
void main() {
  late StreamGateway gateway;
  late RemoteRecognitionRepository repo;
  late Directory documents;
  setUp(() {
    gateway = StreamGateway();
    documents = Directory.systemTemp.createTempSync('recognition-stream');
    repo = RemoteRecognitionRepository(
      Dio(BaseOptions(baseUrl: 'http://fake'))..httpClientAdapter = gateway,
      ProblemImageStore(() async => documents),
    );
  });
  tearDown(() => documents.deleteSync(recursive: true));
  test('S2 success 任意分块及心跳；multipart 冻结字段与默认教材', () async {
    gateway.routes['/v1/recognitions/stream'] = () async => sseBody(
      File(
        '../../services/ai-gateway/tests/fixtures/recognition_stream/success.sse',
      ).readAsStringSync(),
    );
    final events = await repo
        .recognizePage(
          testImage,
          grade: Grade.grade8,
          textbook: TextbookEdition.bnu,
        )
        .toList();
    expect(events.map((e) => e.runtimeType), [
      RecognitionPage,
      RecognitionProblem,
      RecognitionProblem,
      RecognitionRegions,
      RecognitionDone,
    ]);
    final req = gateway.requests.single;
    expect(req.headers['Accept'], 'text/event-stream');
    final form = req.data as FormData;
    expect(Map.fromEntries(form.fields), {
      'mode': 'page',
      'grade': 'grade8',
      'textbook': 'bnu',
    });
    expect(form.files.single.value.filename, 'problem.jpg');
    expect(form.files.single.value.contentType.toString(), 'image/jpeg');
    await repo.recognizePage(testImage).drain<void>();
    expect(Map.fromEntries((gateway.requests.last.data as FormData).fields), {
      'mode': 'page',
      'textbook': 'pep',
    });
  });
  test('page 下载不堵首题，done 后等待 PageImage 才关闭', () async {
    final page = Completer<ResponseBody>();
    gateway.routes['/page.jpg'] = () => page.future;
    gateway.routes['/v1/recognitions/stream'] = () async => sseBody(
      frames([
        f.pageJson(remote: true),
        f.problemJson(0),
        f.regionsJson(1),
        f.envelope('done', 4, {'count': 1}),
      ]),
    );
    final events = <RecognitionEvent>[];
    final done = Completer<void>();
    final sawDone = Completer<void>();
    final sub = repo.recognizePage(testImage).listen((e) {
      events.add(e);
      if (e is RecognitionDone) sawDone.complete();
    }, onDone: done.complete);
    await sawDone.future;
    expect(events.whereType<RecognitionProblem>(), hasLength(1));
    expect(done.isCompleted, isFalse);
    page.complete(ResponseBody.fromBytes([1, 2, 3], 200));
    await done.future;
    expect(events.last, isA<RecognitionPageImage>());
    await sub.cancel();
  });
  test('partial_error 保留两题后抛映射异常', () async {
    gateway.routes['/v1/recognitions/stream'] = () async => sseBody(
      File(
        '../../services/ai-gateway/tests/fixtures/recognition_stream/partial_error.sse',
      ).readAsStringSync(),
    );
    final events = <RecognitionEvent>[];
    await expectLater(
      repo.recognizePage(testImage).forEach(events.add),
      throwsA(
        isA<ServerException>().having((e) => e.code, 'code', 'invalid_output'),
      ),
    );
    expect(events.whereType<RecognitionProblem>(), hasLength(2));
  });
  for (final status in [404, 405, 406, 401, 403, 422, 429, 500]) {
    test('HTTP $status 降级白名单', () async {
      gateway.routes['/v1/recognitions/stream'] = () async =>
          ResponseBody.fromString('{}', status);
      gateway.routes['/v1/recognitions'] = () async => ResponseBody.fromString(
        jsonEncode({
          'problems': [f.problemJson(0)['problem']],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
      if ([404, 405, 406].contains(status)) {
        final events = await repo.recognizePage(testImage).toList();
        expect(events.first.recognitionId, startsWith('legacy'));
        expect(
          gateway.requests.where((r) => r.path == '/v1/recognitions'),
          hasLength(1),
        );
      } else {
        await expectLater(
          repo.recognizePage(testImage).drain<void>(),
          throwsA(isA<AppException>()),
        );
        expect(gateway.requests, hasLength(1));
      }
    });
  }
  test('EOF 没有终态是 NetworkException，协议坏序列是 ServerException', () async {
    gateway.routes['/v1/recognitions/stream'] = () async =>
        sseBody(frames([f.pageJson(), f.problemJson(0)]));
    await expectLater(
      repo.recognizePage(testImage).drain<void>(),
      throwsA(isA<NetworkException>()),
    );
    gateway.routes['/v1/recognitions/stream'] = () async =>
        sseBody(frames([f.pageJson(), f.problemJson(0, seq: 3)]));
    await expectLater(
      repo.recognizePage(testImage).drain<void>(),
      throwsA(isA<ServerException>()),
    );
  });
  test('配图并发下载，后题更快也不得先 yield；每题配图下完才出现', () async {
    final first = Completer<ResponseBody>();
    final second = Completer<ResponseBody>();
    final started = [Completer<void>(), Completer<void>()];
    for (var i = 0; i < 2; i++) {
      gateway.routes['/f$i'] = () {
        started[i].complete();
        return i == 0 ? first.future : second.future;
      };
    }
    Map<String, dynamic> withFigure(int i) {
      final p = f.problemJson(i);
      (p['problem'] as Map<String, dynamic>)['figures'] = [
        {'id': 'f$i', 'url': '/f$i'},
      ];
      return p;
    }

    gateway.routes['/v1/recognitions/stream'] = () async => sseBody(
      frames([
        f.pageJson(),
        withFigure(0),
        withFigure(1),
        f.regionsJson(2),
        f.envelope('done', 5, {'count': 2}),
      ]),
    );
    final events = <RecognitionEvent>[];
    final done = Completer<void>();
    final sub = repo
        .recognizePage(testImage)
        .listen(events.add, onDone: done.complete);
    await Future.wait(started.map((s) => s.future));
    second.complete(ResponseBody.fromBytes([2], 200));
    await pumpEventQueue();
    expect(events.whereType<RecognitionProblem>(), isEmpty);
    first.complete(ResponseBody.fromBytes([1], 200));
    await done.future;
    expect(events.whereType<RecognitionProblem>().map((e) => e.index), [0, 1]);
    for (final p in events.whereType<RecognitionProblem>()) {
      final figure = p.problem.problem.figures.single;
      expect(figure.localPath, isNotNull);
      expect(
        await (await ProblemImageStore(() async => documents)
                .resolve(figure.localPath!))
            .readAsBytes(),
        [p.index + 1],
      );
    }
    await sub.cancel();
  });
  test('下载失败：PageImageFailed，配图保留 url', () async {
    final p = f.problemJson(0);
    (p['problem'] as Map<String, dynamic>)['figures'] = [
      {'id': 'f', 'url': '/missing'},
    ];
    gateway.routes['/v1/recognitions/stream'] = () async => sseBody(
      frames([
        f.pageJson(remote: true),
        p,
        f.regionsJson(1),
        f.envelope('done', 4, {'count': 1}),
      ]),
    );
    final events = await repo.recognizePage(testImage).toList();
    expect(events.whereType<RecognitionPageImageFailed>(), hasLength(1));
    final figure = events
        .whereType<RecognitionProblem>()
        .single
        .problem
        .problem
        .figures
        .single;
    expect(figure.url, '/missing');
    expect(figure.localPath, isNull);
  });
  final errorTypes = <String, Type>{
    'invalid_output': ServerException,
    'engine_unavailable': ServerException,
    'timeout': RequestTimeoutException,
    'content_blocked': ContentBlockedException,
    'recognition_failed': RecognitionFailedException,
    'future-code': RecognitionFailedException,
  };
  for (final entry in errorTypes.entries) {
    test('error ${entry.key} 映射与安全 message', () async {
      gateway.routes['/v1/recognitions/stream'] = () async => sseBody(
        frames([
          f.envelope('error', 1, {
            'code': entry.key,
            'message': 'debug only',
            'retryable': true,
            'stage': 'read',
            'count': 0,
          }),
        ]),
      );
      await expectLater(
        repo.recognizePage(testImage).drain<void>(),
        throwsA(
          isA<AppException>()
              .having((e) => e.runtimeType, 'type', entry.value)
              .having((e) => e.debugMessage, 'debugMessage', 'debug only'),
        ),
      );
    });
  }
  test('收到 page 后 HTTP 404 不降级；连接异常也不降级', () async {
    final body = StreamController<Uint8List>();
    gateway.routes['/v1/recognitions/stream'] = () async =>
        ResponseBody(body.stream, 200);
    final events = <RecognitionEvent>[];
    final future = repo.recognizePage(testImage).forEach(events.add);
    final assertion = expectLater(future, throwsA(isA<ServerException>()));
    body.add(Uint8List.fromList(utf8.encode(frames([f.pageJson()]))));
    body.addError(
      DioException(
        requestOptions: RequestOptions(),
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: RequestOptions(), statusCode: 404),
      ),
    );
    await assertion;
    await body.close();
    expect(events.whereType<RecognitionPage>(), hasLength(1));
    expect(gateway.requests, hasLength(1));
    gateway.routes['/v1/recognitions/stream'] = () async => throw DioException(
      requestOptions: RequestOptions(),
      type: DioExceptionType.connectionError,
    );
    await expectLater(
      repo.recognizePage(testImage).drain<void>(),
      throwsA(isA<NetworkException>()),
    );
    expect(
      gateway.requests.where((r) => r.path == '/v1/recognitions'),
      isEmpty,
    );
  });
  test('降级的旧接口失败保留其异常', () async {
    gateway.routes['/v1/recognitions/stream'] = () async =>
        ResponseBody.fromString('{}', 404);
    gateway.routes['/v1/recognitions'] = () async =>
        ResponseBody.fromString('{}', 429);
    await expectLater(
      repo.recognizePage(testImage).drain<void>(),
      throwsA(isA<RateLimitedException>()),
    );
    expect(gateway.requests.map((r) => r.path), [
      '/v1/recognitions/stream',
      '/v1/recognitions',
    ]);
  });
  for (final phase in ['request', 'figure', 'page', 'after-done']) {
    test('订阅取消传到网络：$phase，取消后不再启动请求', () async {
      final pending = Completer<ResponseBody>();
      final reached = Completer<void>();
      final pageStarted = Completer<void>();
      final p = f.problemJson(0);
      if (phase == 'figure') {
        (p['problem'] as Map<String, dynamic>)['figures'] = [
          {'id': 'f', 'url': '/figure'},
        ];
      }
      gateway.routes['/figure'] = () {
        reached.complete();
        return pending.future;
      };
      gateway.routes['/page.jpg'] = () {
        pageStarted.complete();
        if (phase == 'page') reached.complete();
        return pending.future;
      };
      gateway.routes['/v1/recognitions/stream'] = () async {
        if (phase == 'request') {
          reached.complete();
          return pending.future;
        }
        return sseBody(
          frames([
            f.pageJson(remote: phase == 'page' || phase == 'after-done'),
            p,
            f.regionsJson(1),
            f.envelope('done', 4, {'count': 1}),
          ]),
        );
      };
      final events = <RecognitionEvent>[];
      final sub = repo.recognizePage(testImage).listen((e) {
        events.add(e);
        if (phase == 'after-done' && e is RecognitionDone) reached.complete();
      });
      await reached.future;
      if (phase == 'after-done') await pageStarted.future;
      await sub.cancel();
      await pumpEventQueue();
      final expectedPath = phase == 'figure'
          ? '/figure'
          : phase == 'request'
          ? '/v1/recognitions/stream'
          : '/page.jpg';
      expect(gateway.cancelled, contains(expectedPath));
      final count = gateway.requests.length;
      final eventCount = events.length;
      pending.complete(ResponseBody.fromBytes([1], 200));
      await pumpEventQueue();
      expect(gateway.requests, hasLength(count));
      expect(events, hasLength(eventCount));
    });
  }
  test('换 pageRevision 取消上一版下载，同版 page 重放只下载一次', () async {
    final old = Completer<ResponseBody>();
    final oldStarted = Completer<void>();
    gateway.routes['/page.jpg'] = () {
      oldStarted.complete();
      return old.future;
    };
    gateway.routes['/new.jpg'] = () async => ResponseBody.fromBytes([9], 200);
    final second = f.pageJson(seq: 2, revision: 2, remote: true);
    (second['page'] as Map<String, dynamic>)['url'] = '/new.jpg';
    final body = StreamController<Uint8List>();
    gateway.routes['/v1/recognitions/stream'] = () async =>
        ResponseBody(body.stream, 200);
    final future = repo.recognizePage(testImage).toList();
    body.add(
      Uint8List.fromList(utf8.encode(frames([f.pageJson(remote: true)]))),
    );
    await oldStarted.future;
    body.add(
      Uint8List.fromList(
        utf8.encode(
          frames([
            f.pageJson(remote: true),
            second,
            f.problemJson(0, seq: 3, revision: 2),
            f.regionsJson(1, seq: 4, revision: 2),
            f.envelope('done', 5, {'count': 1}),
          ]),
        ),
      ),
    );
    final events = await future;
    await body.close();
    expect(gateway.cancelled, contains('/page.jpg'));
    expect(gateway.requests.where((r) => r.path == '/page.jpg'), hasLength(1));
    expect(events.whereType<RecognitionPageImage>().single.pageRevision, 2);
    expect(
      events.whereType<RecognitionPageImageFailed>(),
      isEmpty,
      reason: '被取消的旧版本不再发图失败事件',
    );
    old.complete(ResponseBody.fromBytes([1], 200));
  });
  test('downloadPage 成功 / 失败 / 可取消', () async {
    const page = RecognitionPageRef(url: '/page.jpg', width: 10, height: 20);
    gateway.routes['/page.jpg'] = () async =>
        ResponseBody.fromBytes([1, 2], 200);
    final result = await repo.downloadPage(page);
    expect(result!.bytes, [1, 2]);
    expect(result.width, 10);
    expect(result.height, 20);
    expect(result.displayBytes, isNull);
    gateway.routes.remove('/page.jpg');
    await expectLater(repo.downloadPage(page), throwsA(isA<ServerException>()));
    final pending = Completer<ResponseBody>();
    final started = Completer<void>();
    gateway.routes['/page.jpg'] = () {
      started.complete();
      return pending.future;
    };
    final future = repo.downloadPage(page);
    final assertion = expectLater(future, throwsA(isA<CancelledException>()));
    await started.future;
    repo.cancelRecognition();
    await assertion;
    expect(gateway.cancelled, contains('/page.jpg'));
    pending.complete(ResponseBody.fromBytes([3], 200));
  });
}
