import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/core/network/api_client.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/voice_transcription.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

import '../../support/app_harness.dart';

class _Recorder extends Fake implements AudioRecorder {
  final permission = Completer<bool>();
  final chunks = StreamController<Uint8List>();
  final states = StreamController<RecordState>();
  RecordConfig? config;
  bool disposed = false;

  @override
  Future<bool> hasPermission({bool request = true}) => permission.future;

  @override
  Stream<RecordState> onStateChanged() => states.stream;

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    this.config = config;
    return chunks.stream;
  }

  @override
  Future<String?> stop() async {
    chunks.add(Uint8List.fromList([3, 4]));
    await chunks.close();
    return null;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!chunks.isClosed) unawaited(chunks.close());
    unawaited(states.close());
  }
}

class _VoiceNetwork implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final bodies = <Uint8List>[];
  bool failFirst = false;
  Completer<void>? started;
  bool cancelled = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'GET' && options.path == '/v1/learning/records') {
      return ResponseBody.fromString(
        '{"accountId":"test-student","generation":0,"records":[],"cursor":0,"hasMore":false}',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    requests.add(options);
    final bytes = BytesBuilder();
    await for (final chunk in requestStream!) {
      bytes.add(chunk);
    }
    bodies.add(bytes.takeBytes());
    if (started case final pending?) {
      pending.complete();
      await cancelFuture;
      cancelled = true;
    }
    return ResponseBody.fromString(
      jsonEncode({'text': '为什么要先通分？'}),
      failFirst && requests.length == 1 ? 503 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppHarness app;
  late _Recorder recorder;
  late _VoiceNetwork network;
  final voiceButton = find.byWidgetPredicate(
    (widget) => widget is AppTutorComposerButton && widget.tooltip == '语音输入',
  );

  Future<void> open(WidgetTester tester) async {
    recorder = _Recorder();
    network = _VoiceNetwork();
    final dio = Dio(BaseOptions(baseUrl: cloudGatewayOrigin))
      ..httpClientAdapter = network;
    addTearDown(dio.close);
    app = AppHarness(tester);
    await app.start(
      size: const Size(390, 740),
      demoData: false,
      overrides: [
        dioProvider.overrideWithValue(dio),
        voiceRecorderProvider.overrideWithValue(() => recorder),
        askRepositoryProvider.overrideWithValue(MockAskRepository()),
      ],
    );
    app.container.read(serviceModeProvider.notifier).select(ServiceMode.remote);
    app.go(AppRoutes.ask);
    await app.settle();
  }

  Future<void> record(WidgetTester tester) async {
    await tester.tap(voiceButton);
    recorder.permission.complete(true);
    await app.settle();
    expect(recorder.config?.encoder, AudioEncoder.pcm16bits);
    expect(recorder.config?.sampleRate, 16000);
    expect(recorder.config?.numChannels, 1);
    recorder.chunks.add(Uint8List.fromList([1, 2]));
    await tester.pump();
  }

  testWidgets(
    'voice sends PCM WAV, retries, and appends to the editable draft',
    (tester) async {
      await open(tester);
      network.failFirst = true;
      await tester.enterText(find.byType(EditableText), '我想问：');
      await record(tester);
      await tester.tap(find.text('转成文字'));
      await app.settle();
      expect(find.text('语音转写失败，可以重试或继续打字。'), findsOneWidget);
      expect(recorder.disposed, isTrue);
      await tester.tap(find.text('重试'));
      await app.settle();
      final request = network.requests.last;
      expect(request.path, '/v1/voice/transcriptions');
      expect(request.queryParameters, {'language': 'auto'});
      expect(request.contentType, 'audio/wav');
      expect(network.bodies, hasLength(2));
      expect(network.bodies.first, network.bodies.last);
      final wav = network.bodies.last;
      final header = ByteData.sublistView(wav);
      expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(wav.sublist(8, 16)), 'WAVEfmt ');
      expect(header.getUint16(22, Endian.little), 1);
      expect(header.getUint32(24, Endian.little), 16000);
      expect(header.getUint16(34, Endian.little), 16);
      expect(header.getUint32(40, Endian.little), 4);
      expect(wav.sublist(44), [1, 2, 3, 4]);
      final composer = tester.widget<EditableText>(find.byType(EditableText));
      expect(composer.controller.text, '我想问： 为什么要先通分？');
      expect(composer.readOnly, isFalse);
      await tester.enterText(find.byType(EditableText), '我修改过的问题');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await app.settle(30);
      expect(find.text('我修改过的问题'), findsOneWidget);
      expect(voiceButton, findsOneWidget);
      await app.finish();
    },
  );

  testWidgets('denied microphone permission leaves the draft intact', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(EditableText), '草稿');
    await tester.tap(voiceButton);
    recorder.permission.complete(false);
    await app.settle();
    expect(find.text('请在系统设置中允许 AIClass 访问麦克风。'), findsOneWidget);
    expect(recorder.disposed, isTrue);
    expect(network.requests, isEmpty);
    await tester.tap(find.text('取消'));
    await app.settle();
    expect(find.text('草稿'), findsOneWidget);
    await app.finish();
  });

  testWidgets(
    'closing the dialog while permission is pending prevents capture',
    (tester) async {
      await open(tester);
      await tester.tap(voiceButton);
      await app.settle();
      await tester.tap(find.text('取消'));
      recorder.permission.complete(true);
      await app.settle();
      expect(recorder.config, isNull);
      expect(recorder.disposed, isTrue);
      expect(network.requests, isEmpty);
      await app.finish();
    },
  );

  testWidgets('backgrounding a recording disposes it without upload', (
    tester,
  ) async {
    await open(tester);
    await record(tester);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await app.settle();
    expect(find.text('录音或转写已中断，请重新录音。'), findsOneWidget);
    expect(recorder.disposed, isTrue);
    expect(network.requests, isEmpty);
    await app.finish();
  });

  testWidgets('cancel during transcription aborts the request', (tester) async {
    await open(tester);
    await record(tester);
    network.started = Completer<void>();
    await tester.tap(find.text('转成文字'));
    await app.settle();
    expect(network.started!.isCompleted, isTrue);
    await tester.tap(find.text('取消'));
    await app.settle();
    expect(network.cancelled, isTrue);
    expect(find.text('为什么要先通分？'), findsNothing);
    await app.finish();
  });
}
