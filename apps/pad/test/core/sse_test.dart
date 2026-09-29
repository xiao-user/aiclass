import 'package:aiclass_pad/core/network/sse.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<SseEvent>> parse(List<String> lines) =>
    Stream.fromIterable(lines).transform(const SseEventTransformer()).toList();

void main() {
  group('SseEventTransformer', () {
    test('按空行切分事件，读取 event 与 data', () async {
      final events = await parse([
        'event: turn_started',
        'data: {"turnId":"t1"}',
        '',
        'event: block_delta',
        'data: {"delta":"你好"}',
        '',
      ]);
      expect(events.map((e) => e.event), ['turn_started', 'block_delta']);
      expect(events.last.json['delta'], '你好');
    });

    test('多行 data 用换行拼接，注释行（心跳）被忽略', () async {
      final events = await parse([': heartbeat', 'data: a', 'data: b', '']);
      expect(events.single.event, 'message');
      expect(events.single.data, 'a\nb');
    });

    test('兼容 CRLF 与冒号后无空格的写法', () async {
      final events = await parse([
        'event:status\r',
        'data:{"text":"ok"}\r',
        '\r',
      ]);
      expect(events.single.event, 'status');
      expect(events.single.json['text'], 'ok');
    });

    test('流提前结束时，最后一个未以空行收尾的事件也会发出', () async {
      final events = await parse(['event: turn_completed', 'data: {}']);
      expect(events.single.event, 'turn_completed');
    });

    test('读取 id 和 retry', () async {
      final events = await parse(['id: 42', 'retry: 3000', 'data: x', '']);
      expect(events.single.id, '42');
      expect(events.single.retry, 3000);
    });
  });
}
