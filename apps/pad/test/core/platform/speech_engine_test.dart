import 'package:aiclass_pad/core/platform/speech_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 原生层回调 Dart（`onStart` / `onProgress` / `onDone` / `onError`）。
Future<void> nativeCalls(String method, Map<String, Object?> arguments) async {
  const codec = StandardMethodCodec();
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        ChannelSpeechEngine.channelName,
        codec.encodeMethodCall(MethodCall(method, arguments)),
        (_) {},
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(ChannelSpeechEngine.channelName);
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return call.method == 'available' ? true : null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('问能不能念、叫念、停：都带着语言（zh-CN）和编号', () async {
    final engine = ChannelSpeechEngine();
    expect(await engine.available(), isTrue);
    final events = <SpeechEvent>[];
    engine.speak('你好', rate: 1.5).listen(events.add);
    await pumpEventQueue();
    await engine.stop();
    expect(calls.map((c) => c.method), ['available', 'speak', 'stop']);
    expect(calls[1].arguments, {
      'id': 1,
      'text': '你好',
      'rate': 1.5,
      'language': 'zh-CN',
    });
  });

  test('原生层报的进度按编号送到那一段；念完就结束', () async {
    final engine = ChannelSpeechEngine();
    final events = <SpeechEvent>[];
    var closed = false;
    engine
        .speak('进价八十元')
        .listen(events.add, onDone: () => closed = true);
    await pumpEventQueue();
    await nativeCalls('onStart', {'id': 1});
    await nativeCalls('onProgress', {'id': 1, 'start': 0, 'end': 2});
    await nativeCalls('onDone', {'id': 1});
    await pumpEventQueue();
    expect(events[0], isA<SpeechStarted>());
    expect((events[1] as SpeechProgress).end, 2);
    expect(events[2], isA<SpeechDone>());
    expect(closed, isTrue);
  });

  test('被新的一段顶掉的那一段：原生层再报也不收', () async {
    final engine = ChannelSpeechEngine();
    final first = <SpeechEvent>[];
    final second = <SpeechEvent>[];
    engine.speak('第一段').listen(first.add);
    await pumpEventQueue();
    engine.speak('第二段').listen(second.add);
    await pumpEventQueue();
    await nativeCalls('onProgress', {'id': 1, 'start': 0, 'end': 1});
    await nativeCalls('onProgress', {'id': 2, 'start': 0, 'end': 1});
    await pumpEventQueue();
    expect(first, isEmpty);
    expect(second, hasLength(1));
  });

  test('原生层报错：这一段出错并结束', () async {
    final engine = ChannelSpeechEngine();
    final events = <SpeechEvent>[];
    engine.speak('你好').listen(events.add);
    await pumpEventQueue();
    await nativeCalls('onError', {'id': 1, 'message': 'no voice'});
    await pumpEventQueue();
    expect((events.single as SpeechFailed).reason, 'no voice');
  });

  test('没有原生实现（桌面、测试）：说不能念，叫念就出错，停也不报错', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    final engine = ChannelSpeechEngine();
    expect(await engine.available(), isFalse);
    final events = <SpeechEvent>[];
    engine.speak('你好').listen(events.add);
    await pumpEventQueue();
    expect(events.single, isA<SpeechFailed>());
    await engine.stop();
  });

  test('默认的引擎不出声', () async {
    const engine = SilentSpeechEngine();
    expect(await engine.available(), isFalse);
    expect(await engine.speak('你好').first, isA<SpeechFailed>());
  });
}
