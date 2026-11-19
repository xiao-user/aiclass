import 'dart:convert';
import 'dart:io';

import 'package:classroom_protocol/classroom_protocol.dart';
import 'package:test/test.dart';

typedef Json = Map<String, Object?>;

final Json samples = jsonDecode(
  File('../contract/contract-samples.json').readAsStringSync(),
) as Json;

List<Json> listOf(Object? value) => (value! as List<Object?>).cast<Json>();

Json? parse(Json item) {
  final frame = item['frame']! as Json;
  final parsed = item['dir'] == 'student_to_hub'
      ? ClientFrame.fromJson(frame)?.toJson()
      : HubFrame.fromJson(frame)?.toJson();
  return parsed == null ? null : jsonDecode(jsonEncode(parsed)) as Json;
}

Json? scenarioFrame(String id, String type) {
  for (final scenario in listOf(samples['scenarios'])) {
    for (final item in listOf(scenario['frames'])) {
      final frame = item['frame']! as Json;
      if (frame['id'] == id && frame['type'] == type) return frame;
    }
  }
  return null;
}

void main() {
  test('契约样例和生成的模型是同一个协议版本', () {
    expect(samples['protocol'], protocolVersion);
    expect(samples['specVersion'], specVersion);
  });

  group('场景里的每一帧都能解析并原样编码回去', () {
    for (final scenario in listOf(samples['scenarios'])) {
      final frames = listOf(scenario['frames']);
      for (var i = 0; i < frames.length; i++) {
        final item = frames[i];
        final frame = item['frame']! as Json;
        test('${scenario['name']} #$i ${frame['type']}', () {
          expect(parse(item), equals(frame));
        });
      }
    }
  });

  group('反例', () {
    for (final negative in listOf(samples['negativeFrames'])) {
      final frame = negative['frame']! as Json;
      if (negative['studentRejects'] == true) {
        test('${negative['name']}：解析时拒绝', () {
          expect(() => parse(negative), throwsFormatException);
        });
      } else {
        test('${negative['name']}：多余的字段被丢掉', () {
          final original = scenarioFrame(
            frame['id']! as String,
            frame['type']! as String,
          );
          expect(original, isNotNull, reason: '反例应从某个场景的帧改出来');
          expect(parse(negative), equals(original));
        });
      }
    }
  });

  group('信封字段（每种帧都查）', () {
    Json envelopeOf(String type) => {
      'v': 1,
      'type': type,
      'id': '01JD3Q7Z000000000000000098',
      'lessonId': 'les_7Kq2Lm9Pz4Xw',
      'sentAt': '2026-11-11T09:12:00.000Z',
      'body': <String, Object?>{},
    };
    Matcher missing(String field) => throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'message',
        contains('missing "$field"'),
      ),
    );

    test('三类帧加起来没有重复', () {
      final all = [
        ...clientFrameTypes,
        ...hubEventFrameTypes,
        ...hubReplyFrameTypes,
      ];
      expect(all.toSet(), hasLength(all.length));
    });

    for (final type in hubEventFrameTypes) {
      test('$type 缺 rev 时拒绝', () {
        expect(() => HubFrame.fromJson(envelopeOf(type)), missing('rev'));
      });
    }

    for (final type in clientFrameTypes) {
      test('$type 缺 seq 时拒绝', () {
        expect(() => ClientFrame.fromJson(envelopeOf(type)), missing('seq'));
      });
    }
  });

  group('解析规则', () {
    const envelope = <String, Object?>{
      'v': 1,
      'id': '01JD3Q7Z000000000000000099',
      'lessonId': 'les_7Kq2Lm9Pz4Xw',
      'rev': 9,
      'sentAt': '2026-11-11T09:12:00.000Z',
    };

    test('不认识的帧类型返回 null（忽略）', () {
      expect(
        HubFrame.fromJson({
          ...envelope,
          'type': 'future.thing',
          'body': <String, Object?>{},
        }),
        isNull,
      );
      expect(
        ClientFrame.fromJson({
          ...envelope,
          'seq': 1,
          'type': 'item.opened',
          'body': <String, Object?>{},
        }),
        isNull,
      );
    });

    test('不认识的作答形状抛 FormatException', () {
      expect(() => Answer.fromJson({'kind': 'photo'}), throwsFormatException);
    });

    test('整数字段接受 3.0 这样的写法', () {
      final frame = HubFrame.fromJson({
        ...envelope,
        'rev': 3.0,
        'type': 'pick.you',
        'body': <String, Object?>{},
      });
      expect(frame, isA<PickYouFrame>().having((f) => f.rev, 'rev', 3));
    });

    test('事件帧和直接回复靠类型区分，switch 能穷尽', () {
      int? revOf(HubFrame frame) => switch (frame) {
        HubEventFrame(:final rev) => rev,
        HubReplyFrame() => null,
      };
      final event = HubFrame.fromJson({
        ...envelope,
        'type': 'pick.you',
        'body': <String, Object?>{},
      })!;
      final reply = HubFrame.fromJson({
        for (final entry in envelope.entries)
          if (entry.key != 'rev') entry.key: entry.value,
        'type': 'error',
        'body': {'code': 'bad_frame'},
      })!;
      expect(revOf(event), 9);
      expect(revOf(reply), isNull);
    });

    test('相等和哈希按字段比较', () {
      final item = listOf(listOf(samples['scenarios'])[1]['frames'])[1];
      final a = HubFrame.fromJson(item['frame']);
      final b = HubFrame.fromJson(jsonDecode(jsonEncode(item['frame'])));
      expect(a, equals(b));
      expect(a.hashCode, b.hashCode);
      expect(a, isA<ItemOpenedFrame>());
    });

    test('学生端组的帧编码后能解析回同一个对象', () {
      const frame = AnswerSubmitFrame(
        id: '01JD3Q7Z000000000000000042',
        lessonId: 'les_7Kq2Lm9Pz4Xw',
        seq: 4,
        sentAt: '2026-11-11T09:13:00.000Z',
        body: AnswerSubmitBody(
          itemId: 'itm_q002',
          submissionId: '0b6d9f2e-3c1a-4e8b-9d7f-2a4c6e8b0d1f',
          answer: AnswerMultiChoice(options: ['a', 'c']),
          elapsedMs: 3000,
          createdOffline: true,
        ),
      );
      expect(
        ClientFrame.fromJson(jsonDecode(jsonEncode(frame.toJson()))),
        equals(frame),
      );
    });

    test('答案键的公共字段可以直接从基类读', () {
      final key = AnswerKey.fromJson({
        'kind': 'number',
        'text': '0.5',
        'answerLabel': '0.5',
        'keyStatus': 'verified',
      });
      expect(key.keyStatus, KeyStatus.verified);
      expect(key, isA<AnswerKeyNumber>().having((k) => k.text, 'text', '0.5'));
    });
  });
}
