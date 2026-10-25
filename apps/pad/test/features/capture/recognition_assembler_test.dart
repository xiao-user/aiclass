import 'dart:typed_data';

import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_assembler.dart';
import 'package:aiclass_pad/features/capture/domain/recognition_event.dart';
import 'package:flutter_test/flutter_test.dart';

import 'recognition_event_test.dart' as fixtures;

void main() {
  RecognitionAssembler prefix() {
    final a = RecognitionAssembler();
    a.apply(fixtures.event(fixtures.pageJson()));
    a.apply(fixtures.event(fixtures.problemJson(0)));
    return a;
  }

  test('S2 success wire 快照逐字段还原，region 仅由 regions 提供', () async {
    final a = RecognitionAssembler();
    final events = await fixtures.fixture('success');
    for (final e in events) {
      a.apply(e);
    }
    expect(a.snapshot.status, RecognitionStatus.complete);
    final wire = a.snapshot.wire;
    expect(wire['page'], isNull);
    final problems = wire['problems'] as List<dynamic>;
    for (var i = 0; i < 2; i++) {
      final p = events[i + 1] as RecognitionProblem;
      final expected = Map<String, dynamic>.from(
        p.wire['problem'] as Map<String, dynamic>,
      );
      expected['recognition'] = {
        ...expected['recognition'] as Map<String, dynamic>,
        'region': {'x': 0.05, 'y': 0.1, 'width': 0.9, 'height': 0.1},
      };
      expect(problems[i], expected);
    }
  });
  test('相同重放忽略，未知事件计入 seq，终态后忽略', () {
    final a = prefix();
    final before = a.snapshot;
    expect(a.apply(fixtures.event(fixtures.problemJson(0))), same(before));
    a.apply(fixtures.event(fixtures.envelope('future', 3)));
    a.apply(fixtures.event(fixtures.regionsJson(1, seq: 4)));
    a.apply(fixtures.event(fixtures.envelope('done', 5, {'count': 1})));
    final done = a.snapshot;
    expect(
      a.apply(fixtures.event(fixtures.problemJson(1, seq: 6))),
      same(done),
    );
  });
  final bads = <String, Map<String, dynamic>>{
    '重复不同内容': {...fixtures.problemJson(0), 'index': 4},
    '缺号': fixtures.problemJson(1, seq: 4),
    '乱序': fixtures.problemJson(1, seq: 1),
    'itemId 不正确': {...fixtures.problemJson(1), 'itemId': 'bad'},
    '重复 item': {...fixtures.problemJson(1), 'itemId': 'rec_test:0'},
    'index 不连续': fixtures.problemJson(2, seq: 3),
    'problem revision': fixtures.problemJson(1, revision: 2),
    'regions revision': fixtures.regionsJson(1, seq: 3, revision: 2),
    'regions 少项': fixtures.regionsJson(0, seq: 3),
    'regions 多项': fixtures.regionsJson(2, seq: 3),
    'regions 未知 item': {
      ...fixtures.regionsJson(1, seq: 3),
      'items': [
        {'itemId': 'other:0', 'index': 0},
      ],
    },
    'done 未见 regions': fixtures.envelope('done', 3, {'count': 1}),
    '首题之后换 page': fixtures.pageJson(seq: 3, revision: 2),
  };
  for (final entry in bads.entries) {
    test('拒绝 ${entry.key}，保留此前题，失败后忽略', () {
      final a = prefix();
      expect(
        () => a.apply(fixtures.event(entry.value)),
        throwsA(isA<RecognitionProtocolException>()),
      );
      expect(a.snapshot.problems, hasLength(1));
      expect(a.snapshot.status, RecognitionStatus.failed);
      a.apply(fixtures.event(fixtures.problemJson(1)));
      expect(a.snapshot.problems, hasLength(1));
    });
  }
  test('done 数量必须相等', () {
    final a = prefix()..apply(fixtures.event(fixtures.regionsJson(1, seq: 3)));
    expect(
      () => a.apply(fixtures.event(fixtures.envelope('done', 4, {'count': 2}))),
      throwsA(isA<RecognitionProtocolException>()),
    );
  });
  test('page 只能从 1 递增，首题前换版本，空页及 done(0)', () {
    final a = RecognitionAssembler();
    a.apply(fixtures.event(fixtures.pageJson()));
    a.apply(fixtures.event(fixtures.pageJson(seq: 2, revision: 2)));
    a.apply(fixtures.event(fixtures.regionsJson(0, seq: 3, revision: 2)));
    a.apply(fixtures.event(fixtures.envelope('done', 4, {'count': 0})));
    expect(a.snapshot.pageRevision, 2);
    expect(a.snapshot.toResult().problems, isEmpty);
  });
  test('原始事件重复比较忽略 JSON 键序，但不忽略未知字段内容变化', () {
    final a = prefix();
    final json = fixtures.problemJson(0);
    final reversed = Map<String, dynamic>.fromEntries(
      json.entries.toList().reversed,
    );
    expect(a.apply(fixtures.event(reversed)).problems, hasLength(1));
    expect(
      () => a.apply(fixtures.event({...json, 'futureField': true})),
      throwsA(isA<RecognitionProtocolException>()),
    );
  });
  for (final version in [0, 2, -1]) {
    test('首个 pageRevision $version 非 1 被拒绝', () {
      final a = RecognitionAssembler();
      expect(
        () => a.apply(fixtures.event(fixtures.pageJson(revision: version))),
        throwsA(isA<RecognitionProtocolException>()),
      );
    });
  }
  test('首事件 error 合法，终态后 wire 不再写入；未知事件缺号仍失败', () {
    final a = RecognitionAssembler();
    a.apply(
      fixtures.event(
        fixtures.envelope('error', 1, {
          'code': 'timeout',
          'message': 'debug',
          'retryable': true,
          'stage': 'read',
          'count': 0,
        }),
      ),
    );
    final before = a.snapshot;
    expect(a.apply(fixtures.event(fixtures.pageJson(seq: 2))), same(before));
    final b = RecognitionAssembler();
    expect(
      () => b.apply(fixtures.event(fixtures.envelope('future', 2))),
      throwsA(isA<RecognitionProtocolException>()),
    );
  });
  test(
    '明确无框的 regions 仍须覆盖每一题；重复 item / regions / problem-after-regions 拒绝',
    () {
      final a = prefix();
      a.apply(
        fixtures.event({
          ...fixtures.regionsJson(1, seq: 3),
          'items': [
            {'itemId': 'rec_test:0', 'index': 0},
          ],
        }),
      );
      a.apply(fixtures.event(fixtures.envelope('done', 4, {'count': 1})));
      expect(a.snapshot.toResult().problems.single.region, isNull);
      expect(a.snapshot.wire['problems'], [fixtures.problemJson(0)['problem']]);
      final b = prefix()..apply(fixtures.event(fixtures.problemJson(1)));
      expect(
        () => b.apply(
          fixtures.event({
            ...fixtures.regionsJson(2),
            'items': [
              {'itemId': 'rec_test:0', 'index': 0},
              {'itemId': 'rec_test:0', 'index': 0},
            ],
          }),
        ),
        throwsA(isA<RecognitionProtocolException>()),
      );
      final c = prefix()
        ..apply(fixtures.event(fixtures.regionsJson(1, seq: 3)));
      expect(
        () => c.apply(fixtures.event(fixtures.regionsJson(1, seq: 4))),
        throwsA(isA<RecognitionProtocolException>()),
      );
      final d = prefix()
        ..apply(fixtures.event(fixtures.regionsJson(1, seq: 3)));
      expect(
        () => d.apply(fixtures.event(fixtures.problemJson(1, seq: 4))),
        throwsA(isA<RecognitionProtocolException>()),
      );
    },
  );
  test('本地图片事件只认当前请求和当前底图版本', () {
    final a = prefix();
    RecognizedPage page(int width) =>
        RecognizedPage(bytes: Uint8List(1), width: width, height: 10);
    a.apply(
      RecognitionPageImage(
        recognitionId: 'rec_test',
        pageRevision: 2,
        page: page(1),
      ),
    );
    a.apply(
      RecognitionPageImage(
        recognitionId: 'other',
        pageRevision: 1,
        page: page(2),
      ),
    );
    expect(a.snapshot.downloadedPage, isNull, reason: '版本、请求都对不上');
    a.apply(
      RecognitionPageImage(
        recognitionId: 'rec_test',
        pageRevision: 1,
        page: page(3),
      ),
    );
    expect(a.snapshot.downloadedPage!.width, 3);
  });
  test('page 必须先于 problem / regions；recognitionId 不得变；error count 校验', () {
    for (final json in [
      fixtures.problemJson(0, seq: 1),
      fixtures.regionsJson(0, seq: 1),
    ]) {
      expect(
        () => RecognitionAssembler().apply(fixtures.event(json)),
        throwsA(isA<RecognitionProtocolException>()),
      );
    }
    final a = prefix();
    expect(
      () => a.apply(
        fixtures.event({...fixtures.problemJson(1), 'recognitionId': 'other'}),
      ),
      throwsA(isA<RecognitionProtocolException>()),
    );
    // 没有别的校验会拦它：只有 recognitionId 的检查能拒绝
    final other = prefix();
    expect(
      () => other.apply(
        fixtures.event({
          ...fixtures.envelope('future', 3),
          'recognitionId': 'other',
        }),
      ),
      throwsA(isA<RecognitionProtocolException>()),
    );
    final b = prefix();
    expect(
      () => b.apply(
        fixtures.event(
          fixtures.envelope('error', 3, {
            'code': 'timeout',
            'message': 'debug',
            'retryable': true,
            'stage': 'read',
            'count': 2,
          }),
        ),
      ),
      throwsA(isA<RecognitionProtocolException>()),
    );
  });
}
