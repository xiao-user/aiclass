import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/core/network/sse.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_event.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> envelope(
  String name,
  int seq, [
  Map<String, dynamic> fields = const {},
]) => {'recognitionId': 'rec_test', 'seq': seq, 'event': name, ...fields};
Map<String, dynamic> pageJson({
  int seq = 1,
  int revision = 1,
  bool remote = false,
}) => envelope('page', seq, {
  'pageRevision': revision,
  'width': 200,
  'height': 300,
  if (remote) 'page': {'url': '/page.jpg', 'width': 200, 'height': 300},
});
Map<String, dynamic> problemJson(int index, {int? seq, int revision = 1}) =>
    envelope('problem', seq ?? index + 2, {
      'pageRevision': revision,
      'itemId': 'rec_test:$index',
      'index': index,
      'problem': {
        'id': 'same-bank-id',
        'stem': '题目 $index 中文',
        'type': 'choice',
        'subject': 'math',
        'grade': 'grade8',
        'options': [
          {'key': 'A', 'text': '甲'},
        ],
        'figures': <Map<String, dynamic>>[],
        'knowledgePointIds': ['equation'],
        'bankHit': true,
        'recognition': {'label': '$index', 'section': '选择题', 'confidence': 0.7},
      },
    });
Map<String, dynamic> regionsJson(int count, {int? seq, int revision = 1}) =>
    envelope('regions', seq ?? count + 2, {
      'pageRevision': revision,
      'items': [
        for (var i = 0; i < count; i++)
          {
            'itemId': 'rec_test:$i',
            'index': i,
            'region': {'x': 0.1, 'y': 0.2, 'width': 0.7, 'height': 0.1},
          },
      ],
    });
RecognitionEvent event(Map<String, dynamic> json) =>
    RecognitionEvent.parse(json['event'] as String, jsonEncode(json));
Future<List<RecognitionEvent>> fixture(String name) async => [
  await for (final sse in Stream.value(
    File(
      '../../services/ai-gateway/tests/fixtures/recognition_stream/$name.sse',
    ).readAsStringSync(),
  ).transform(const LineSplitter()).transform(const SseEventTransformer()))
    RecognitionEvent.parse(sse.event, sse.data),
];
void main() {
  test('解析全部事件、camelCase 与省略 null', () async {
    final events = await fixture('success');
    expect(events.map((e) => e.runtimeType), [
      RecognitionPage,
      RecognitionProblem,
      RecognitionProblem,
      RecognitionRegions,
      RecognitionDone,
    ]);
    expect((events.first as RecognitionPage).page, isNull);
    final p = event(problemJson(0)) as RecognitionProblem;
    expect(p.problem.problem.knowledgePointIds, ['equation']);
    expect(p.problem.region, isNull);
    expect(p.itemId, 'rec_test:0');
    expect(
      (event(pageJson(remote: true)) as RecognitionPage).page!.url,
      '/page.jpg',
    );
    expect((await fixture('partial_error')).last, isA<RecognitionError>());
  });
  test('SSE 事件名和 JSON 里的 event 对不上是协议错误', () {
    expect(
      () => RecognitionEvent.parse(
        'done',
        jsonEncode(envelope('future', 2, {'count': 0})),
      ),
      throwsA(isA<RecognitionProtocolException>()),
    );
  });
  test('未知事件保留信封以计 seq', () {
    final e = event(envelope('future', 2, {'extra': true}));
    expect(e, isA<RecognitionUnknown>());
    expect(e.seq, 2);
  });
  for (final bad in <Map<String, dynamic>>[
    {...pageJson()}..remove('recognitionId'),
    {...pageJson(), 'seq': '1'},
    {...pageJson(), 'width': 1.5},
    {...pageJson(), 'height': null},
    {...problemJson(0)}..remove('itemId'),
    {
      ...problemJson(0),
      'problem': {
        ...(problemJson(0)['problem'] as Map<String, dynamic>),
        'recognition': {
          'label': '0',
          'region': {'x': 0.1, 'y': 0.2, 'width': 0.3, 'height': 0.1},
        },
      },
    },
    {...problemJson(0), 'index': false},
    {
      ...problemJson(0),
      'problem': {'id': 'p'},
    },
    {...regionsJson(1), 'items': 'bad'},
    envelope('done', 1, {'count': '0'}),
    envelope('error', 1, {
      'code': 'timeout',
      'message': 'x',
      'retryable': 'true',
      'stage': 'read',
      'count': 0,
    }),
  ]) {
    test(
      '必需字段和类型严格校验 ${jsonEncode(bad)}',
      () => expect(
        () => event(bad),
        throwsA(isA<RecognitionProtocolException>()),
      ),
    );
  }
}
