import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/data/recognition_repositories.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_assembler.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_repository.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recognition_stream_mock_test.dart' show sameResult;

/// 按路径返回预设响应的网络层。
class _FakeGateway implements HttpClientAdapter {
  _FakeGateway(this.routes);

  final Map<String, ResponseBody Function()> routes;
  final requests = <RequestOptions>[];
  final uploads = <Uint8List>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) {
      final body = BytesBuilder();
      await for (final chunk in requestStream) {
        body.add(chunk);
      }
      uploads.add(body.takeBytes());
    }
    final route = routes[options.path];
    return route?.call() ??
        ResponseBody.fromString('{"error":{"code":"not_found"}}', 404);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

ResponseBody _png() => ResponseBody.fromBytes(
  Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]),
  200,
  headers: {
    Headers.contentTypeHeader: ['image/png'],
  },
);

/// 网关的识题响应（ai-protocol.md §3）。
const _response = {
  'problems': [
    {
      'id': 'prb_1',
      'type': 'solve',
      'stem': r'如图，在 $\triangle ABC$ 中，求 $CD$ 的长。',
      'figures': [
        {'id': 'fig1', 'url': '/v1/files/fig_aaaa.png'},
      ],
      'recognition': {
        'label': '6',
        'section': '三、解答题',
        'region': {'x': 0.07, 'y': 0.6, 'width': 0.8, 'height': 0.2},
        'confidence': 0.62,
      },
    },
  ],
  'page': {'url': '/v1/files/pg_bbbb.jpg', 'width': 1674, 'height': 2191},
};

void main() {
  late Directory documents;
  late _FakeGateway gateway;
  late RemoteRecognitionRepository repository;
  final image = ProcessedImage(
    bytes: Uint8List.fromList([1, 2, 3]),
    displayBytes: Uint8List.fromList([9, 8, 7, 6]),
    width: 10,
    height: 10,
    quality: const ImageQuality(
      sharpness: 100,
      brightness: 128,
      isBlurry: false,
      isDark: false,
      isOverexposed: false,
    ),
  );

  setUp(() {
    documents = Directory.systemTemp.createTempSync('remote_recognition_test');
    gateway = _FakeGateway({
      '/v1/recognitions': () => _json(_response),
      '/v1/files/fig_aaaa.png': _png,
      '/v1/files/pg_bbbb.jpg': _png,
    });
    final dio = Dio(BaseOptions(baseUrl: 'http://gateway'))
      ..httpClientAdapter = gateway;
    repository = RemoteRecognitionRepository(
      dio,
      ProblemImageStore(() async => documents),
    );
  });

  tearDown(() => documents.deleteSync(recursive: true));

  test('整页识题：解析识别信息，下载矫正后的整页和裁出的图形', () async {
    final result = await repository.recognize(
      image,
      mode: CaptureMode.page,
      grade: Grade.grade8,
    );

    final form = gateway.requests.first.data as FormData;
    final body = latin1.decode(gateway.uploads.single);
    expect(
      body.contains(latin1.decode(image.bytes)),
      isTrue,
      reason: '整页上传彩色原图',
    );
    expect(
      body.contains(latin1.decode(image.displayBytes!)),
      isFalse,
      reason: '显示滤镜图不上传',
    );
    expect(
      {for (final f in form.fields) f.key: f.value},
      {'mode': 'page', 'grade': 'grade8'},
    );

    final problem = result.problems.single;
    expect(problem.label, '6');
    expect(problem.section, '三、解答题');
    expect(problem.region, const Rect.fromLTWH(0.07, 0.6, 0.8, 0.2));
    expect(problem.needsReview, isTrue);

    final figure = problem.problem.figures.single;
    expect(File('${documents.path}/${figure.localPath}').existsSync(), isTrue);

    expect(result.page!.width, 1674);
    expect(result.page!.bytes, isNotEmpty);
  });

  test('图形或整页下载失败不影响识题结果', () async {
    gateway.routes
      ..remove('/v1/files/fig_aaaa.png')
      ..remove('/v1/files/pg_bbbb.jpg');
    final result = await repository.recognize(image, mode: CaptureMode.page);
    // 图保留地址、没有本地文件：界面提示没加载，网关讲题时凭地址取图
    final figure = result.problems.single.problem.figures.single;
    expect(figure.url, '/v1/files/fig_aaaa.png');
    expect(figure.localPath, isNull);
    expect(result.page, isNull);
  });
  test('旧 JSON → 事件 → 折叠完整一致，含配图本地路径及 page 字节；可选教材只在提供时发', () async {
    final result = await repository.recognize(
      image,
      mode: CaptureMode.page,
      textbook: TextbookEdition.bnu,
    );
    expect(Map.fromEntries((gateway.requests.first.data as FormData).fields), {
      'mode': 'page',
      'textbook': 'bnu',
    });
    final a = RecognitionAssembler();
    for (final event in recognitionEventsFromResult(
      result,
      recognitionId: 'legacy-fixed',
      width: image.width,
      height: image.height,
    )) {
      a.apply(event);
    }
    sameResult(a.snapshot.toResult(), result);
  });
}
