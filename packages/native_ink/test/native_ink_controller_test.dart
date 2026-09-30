import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_ink/native_ink.dart';

/// 通道协议（docs/tech/native-ink.md「通道协议」）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const viewId = 7;
  const channel = MethodChannel('native_ink/$viewId');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> sent;

  setUp(() {
    sent = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent.add(call);
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  final stroke = InkStrokeData(
    id: 's1',
    color: 0xFF1F4FD0,
    width: 3,
    points: Float64List.fromList([10, 20, 0.5, 12, 24, 0.7]),
  );

  test('画布创建前发出的命令会排队，创建后按顺序补发', () async {
    final controller = NativeInkController();
    await controller.setPen(color: const Color(0xFF1F4FD0), width: 4);
    await controller.setStylusOnly(true);
    expect(sent, isEmpty);

    controller.attach(viewId);
    await Future<void>.delayed(Duration.zero);
    expect(sent.map((c) => c.method), ['setTool', 'setStylusOnly']);
    expect(sent.first.arguments, {
      'tool': 'pen',
      'color': 0xFF1F4FD0,
      'width': 4.0,
    });
  });

  test('增删笔迹的参数格式', () async {
    final controller = NativeInkController()..attach(viewId);
    await controller.setStrokes([stroke]);
    await controller.removeStrokes(['s1']);
    await controller.setEraser();
    await controller.clear();

    final strokes = (sent[0].arguments as Map)['strokes'] as List;
    expect((strokes.single as Map)['points'], isA<Float64List>());
    expect(sent[1].arguments, {
      'ids': ['s1'],
    });
    expect(sent[2].arguments, {'tool': 'eraser'});
    expect(sent[3].method, 'clear');
  });

  test('收到写完的一笔、橡皮位置、检测到手写笔', () async {
    final finished = <InkStrokeData>[];
    final erased = <Offset>[];
    var stylus = 0;
    NativeInkController(
      onStrokeFinished: finished.add,
      onEraseAt: erased.add,
      onStylusDetected: () => stylus++,
    ).attach(viewId);

    Future<void> fromNative(String method, [Object? arguments]) =>
        messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );

    await fromNative('strokeFinished', {'stroke': stroke.toMap()});
    await fromNative('eraseAt', {'x': 3.0, 'y': 4.5});
    await fromNative('stylusDetected');

    expect(finished.single.id, 's1');
    expect(finished.single.pointCount, 2);
    expect(finished.single.color, 0xFF1F4FD0);
    expect(erased.single, const Offset(3, 4.5));
    expect(stylus, 1);
  });

  test('命令失败不抛给调用方，交给 onError', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'ink', message: 'broken');
    });
    final errors = <Object>[];
    final controller = NativeInkController(onError: errors.add)
      ..attach(viewId);

    await controller.setStrokes([stroke]);
    expect(errors.single, isA<PlatformException>());

    // 原生侧没有注册这个画布的通道
    messenger.setMockMethodCallHandler(channel, null);
    await controller.clear();
    expect(errors.last, isA<MissingPluginException>());
  });

  test('没有原生实现的环境（测试、不支持的平台）不可用', () async {
    expect(await NativeInkView.isAvailable(), isFalse);
  });
}
