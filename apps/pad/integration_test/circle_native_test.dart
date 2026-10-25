import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/app.dart';
import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/ask/presentation/ask_controller.dart';
import 'package:aiclass_pad/features/ask/presentation/ask_page.dart';
import 'package:aiclass_pad/features/ask/presentation/circle_ask_panel.dart';
import 'package:aiclass_pad/features/history/presentation/conversation_history_page.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/shared/circle/circle_source.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/history/conversation_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:native_ink/native_ink.dart';
import 'package:sembast/sembast.dart';

/// Real platform view + real window snapshot. Strokes are seeded test data,
/// not evidence of physical Pencil/stylus or palm-rejection performance.
/// Optional live run: --dart-define=CIRCLE_LIVE_GATEWAY=http://127.0.0.1:8788
const gateway = String.fromEnvironment('CIRCLE_LIVE_GATEWAY');

/// Deterministic wrap-up while the real iOS text input is focused.
class _KeyboardAsk extends MockAskRepository {
  final finish = Completer<void>();
  int calls = 0;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) async* {
    calls++;
    yield* super.startSession(
      sessionId: sessionId,
      question: question,
      context: context,
    );
    await finish.future;
    yield const TutorEvent.turnStarted(turnId: 'keyboard-wrap');
    yield const TutorEvent.turnCompleted(
      turnId: 'keyboard-wrap',
      phase: TutorPhase.completed,
      awaiting: AwaitingInput(),
      hint: HintState(available: false),
    );
  }
}

class RecordingReader extends SelectionReader {
  RecordingReader()
    : super(
        Dio(
          BaseOptions(
            baseUrl: gateway.isEmpty ? 'http://127.0.0.1:8788' : gateway,
            receiveTimeout: const Duration(seconds: 40),
          ),
        ),
        mock: gateway.isEmpty,
      );
  Uint8List? submitted;
  String? transcription;
  Duration? elapsed;
  @override
  Future<String?> read(
    Uint8List image,
    String source,
    CancelToken cancel,
  ) async {
    submitted = image;
    final watch = Stopwatch()..start();
    transcription = await super.read(image, source, cancel);
    elapsed = watch.elapsed;
    return transcription;
  }
}

Future<void> until(
  WidgetTester tester,
  bool Function() predicate, {
  int seconds = 60,
}) async {
  final watch = Stopwatch()..start();
  while (!predicate()) {
    if (watch.elapsed > Duration(seconds: seconds)) fail('condition timed out');
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<int> redPixels(Uint8List png, {bool blue = false}) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  var count = 0;
  for (var i = 0; i < bytes.length; i += 4) {
    final primary = bytes[i + (blue ? 2 : 0)];
    final other = bytes[i + (blue ? 0 : 2)];
    if (primary > 150 &&
        primary > bytes[i + 1] * 2 &&
        primary > other * 2 &&
        bytes[i + 3] > 150) {
      count++;
    }
  }
  image.dispose();
  codec.dispose();
  return count;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native ink survives window capture and global selection', (
    tester,
  ) async {
    final errors = <Object>[];
    final ink = NativeInkController(onError: errors.add);
    final reader = RecordingReader();
    final keyboardAsk = _KeyboardAsk();
    final nativeKey = GlobalKey();
    final db = await AppDatabase.inMemory();
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/me/conversations/:id',
          builder: (_, state) =>
              ConversationHistoryPage(sessionId: state.pathParameters['id']),
        ),
        GoRoute(
          path: '/home',
          builder: (context, state) => CircleBackHandler(
            child: CircleSource(
              content: const CircleContent(
                id: 'native-qa',
                text: r'原题：解方程 $2x+3=11$。',
              ),
              child: AppScaffold(
                title: const Text('圈选原生验收'),
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ColoredBox(
                        color: Color(0xff0040e0),
                        child: SizedBox(width: 50, height: 50),
                      ),
                      const MathText(r'原题：解方程 $2x+3=11$。'),
                      SizedBox(
                        key: nativeKey,
                        width: 400,
                        height: 220,
                        child: NativeInkView(controller: ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          secureStoreProvider.overrideWithValue(InMemorySecureStore()),
          appRouterProvider.overrideWithValue(router),
          appConfigProvider.overrideWithValue(
            AppConfig(
              environment: AppEnvironment.dev,
              apiBaseUrl: gateway.isEmpty ? 'http://127.0.0.1:8788' : gateway,
              useMockServices: gateway.isEmpty,
              seedDemoData: false,
              appVersion: 'circle-native-qa',
              nativeInk: true,
            ),
          ),
          selectionReaderProvider.overrideWithValue(reader),
          if (gateway.isEmpty)
            askRepositoryProvider.overrideWithValue(keyboardAsk),
        ],
        child: const AiClassApp(),
      ),
    );
    await until(tester, () => ink.attached);
    expect(await NativeInkView.isAvailable(), isTrue);
    await tester.pump(const Duration(milliseconds: 600));
    final before = (await NativeInkView.captureWindow())!;
    final output = Directory('${Directory.systemTemp.path}/circle-native-qa')
      ..createSync(recursive: true);
    await File('${output.path}/before.png').writeAsBytes(before);
    debugPrint('CIRCLE_QA output=${output.path}');
    expect(
      await redPixels(before, blue: true),
      greaterThan(300),
      reason: 'snapshot must contain Flutter-rendered content as well as native views',
    );
    InkStrokeData stroke(String id, List<Offset> points) => InkStrokeData(
      id: id,
      color: 0xffe02020,
      width: 5,
      points: Float64List.fromList([
        for (final p in points) ...[p.dx, p.dy, .5],
      ]),
    );
    // Handwritten x + 3. These are input coordinates for PencilKit / Jetpack Ink.
    await ink.setStrokes([
      stroke('x1', [const Offset(60, 75), const Offset(110, 125)]),
      stroke('x2', [const Offset(110, 75), const Offset(60, 125)]),
      stroke('plus1', [const Offset(140, 100), const Offset(185, 100)]),
      stroke('plus2', [const Offset(162, 78), const Offset(162, 122)]),
      stroke('three', [
        const Offset(215, 78),
        const Offset(235, 72),
        const Offset(250, 85),
        const Offset(233, 99),
        const Offset(251, 110),
        const Offset(241, 127),
        const Offset(215, 124),
      ]),
    ]);
    await tester.pump(const Duration(milliseconds: 600));
    expect(errors, isEmpty);
    final captureWatch = Stopwatch()..start();
    final after = (await NativeInkView.captureWindow())!;
    final captureMs = captureWatch.elapsedMilliseconds;
    final beforeRed = await redPixels(before),
        afterRed = await redPixels(after);
    expect(
      afterRed - beforeRed,
      greaterThan(300),
      reason: 'real platform-view ink must appear in the window snapshot',
    );
    final box = tester.getRect(find.byKey(nativeKey));
    final center = box.topLeft + const Offset(160, 100);
    await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
    await until(
      tester,
      () => find.textContaining('用笔或手指圈住').evaluate().isNotEmpty,
    );
    final beforeRecords = await AppDatabase.practiceRecords.count(db.db);
    final gesture = await tester.startGesture(
      center + const Offset(140, 0),
      kind: PointerDeviceKind.stylus,
    );
    for (var i = 1; i <= 60; i++) {
      await gesture.moveTo(
        center +
            Offset(
              140 * math.cos(i * math.pi / 30),
              80 * math.sin(i * math.pi / 30),
            ),
      );
    }
    await gesture.up();
    await until(tester, () => reader.submitted != null);
    expect(
      await redPixels(reader.submitted!),
      greaterThan(300),
      reason: 'the image actually submitted for reading must retain ink',
    );
    await File('${output.path}/window.png').writeAsBytes(after);
    await File('${output.path}/selection.png').writeAsBytes(reader.submitted!);
    await until(
      tester,
      () => find.byType(CircleAskPanel).evaluate().isNotEmpty,
    );
    final panel = tester.widget<CircleAskPanel>(find.byType(CircleAskPanel));
    await until(
      tester,
      () => find
          .byKey(const ValueKey('circle-thinking-capsule'))
          .evaluate()
          .isEmpty,
    );
    expect(find.text('重新圈选'), findsOneWidget);
    final floating = find.byKey(const ValueKey('circle-floating-frame'));
    final originalPosition = tester.getRect(floating).topLeft;
    await File('${output.path}/panel.png')
        .writeAsBytes((await NativeInkView.captureWindow())!);
    await tester.drag(
      find.byKey(const ValueKey('circle-panel-drag')),
      const Offset(-40, -30),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getRect(floating).topLeft, isNot(originalPosition));
    expect(
      tester.widget<CircleAskPanel>(find.byType(CircleAskPanel)).sessionId,
      panel.sessionId,
    );
    expect(panel.selection.contextText, contains('2x+3=11'));
    expect(reader.transcription, isNotEmpty);
    if (gateway.isEmpty) {
      final field = find.descendant(
        of: find.byType(CircleAskPanel),
        matching: find.byType(EditableText),
      );
      final editor = tester.state<EditableTextState>(field);
      await tester.tap(field);
      await tester.pump(const Duration(milliseconds: 500));
      debugPrint(
        'CIRCLE_QA inputFocus=${tester.widget<EditableText>(field).focusNode.hasFocus}',
      );
      await File('${output.path}/input-focused.png')
          .writeAsBytes((await NativeInkView.captureWindow())!);
      double keyboardHeight() =>
          MediaQuery.viewInsetsOf(tester.element(field)).bottom;
      await until(tester, () => keyboardHeight() > 0, seconds: 15);
      await tester.enterText(field, '为什么要这样算');
      keyboardAsk.finish.complete();
      await tester.pump(const Duration(seconds: 1));
      expect(tester.state<EditableTextState>(field), same(editor));
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
      expect(tester.widget<EditableText>(field).controller.text, '为什么要这样算');
      expect(keyboardHeight(), greaterThan(0));
      expect(
        tester.getRect(floating).bottom,
        lessThanOrEqualTo(
          MediaQuery.sizeOf(tester.element(field)).height - keyboardHeight(),
        ),
      );
      expect(keyboardAsk.calls, 1);
      await File('${output.path}/keyboard.png')
          .writeAsBytes((await NativeInkView.captureWindow())!);
      debugPrint('CIRCLE_QA keyboardStayedOpen height=${keyboardHeight()}');
    }
    if (gateway.isNotEmpty) {
      final normalized = reader.transcription!.replaceAll(
        RegExp(r'[^a-zA-Z0-9+]'),
        '',
      );
      expect(normalized.toLowerCase(), contains('x+3'));
      final askPage = find.descendant(
        of: find.byType(CircleAskPanel),
        matching: find.byType(AskPage),
      );
      final panelScope = ProviderScope.containerOf(
        tester.element(askPage),
        listen: false,
      );
      final provider = askControllerProvider((
        sessionId: panel.sessionId,
        question: panel.question,
      ));
      await until(
        tester,
        () =>
            !panelScope.read(provider).loading &&
            !panelScope.read(provider).responding,
        seconds: 90,
      );
      expect(panelScope.read(provider).error, isNull);
      expect(
        panelScope
            .read(provider)
            .session!
            .turns
            .any((t) => t.blocks.isNotEmpty),
        isTrue,
      );
      final visible = panelScope
          .read(provider)
          .session!
          .turns
          .expand((t) => t.blocks)
          .map((b) => b.toJson()['markdown'])
          .whereType<String>()
          .join('\n');
      debugPrint('CIRCLE_QA response=$visible');
    }
    expect(await AppDatabase.practiceRecords.count(db.db), beforeRecords);
    // These logs contain only synthetic learning content and timings.
    debugPrint(
      'CIRCLE_QA captureMs=$captureMs redBefore=$beforeRed redAfter=$afterRed readMs=${reader.elapsed?.inMilliseconds} text=${reader.transcription} output=${output.path}',
    );
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CIRCLE_MIRROR_HOLD')) {
      debugPrint('CIRCLE_QA mirror frame ready');
      await Future<void>.delayed(const Duration(seconds: 30));
    }
    panel.onClose();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(CircleAskPanel), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AiClassApp)),
      listen: false,
    );
    final archive = container.read(conversationStoreProvider);
    final saved = await archive.get(panel.sessionId);
    expect(saved, isNotNull);
    final image = await container
        .read(problemImageStoreProvider)
        .resolve(saved!.origin['imagePath'] as String);
    expect(await redPixels(await image.readAsBytes()), greaterThan(300));
    final callsBeforeHistory = keyboardAsk.calls;
    unawaited(router.push('/me/conversations/${panel.sessionId}'));
    await until(
      tester,
      () => find.byType(ConversationHistoryPage).evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(seconds: 1));
    final historyField = find.byType(EditableText);
    expect(historyField, findsOneWidget);
    expect(
      tester.widget<EditableText>(historyField).focusNode.hasFocus,
      isFalse,
    );
    if (gateway.isEmpty) expect(keyboardAsk.calls, callsBeforeHistory);
    expect(find.text('当时圈选的内容'), findsOneWidget);
    expect(await AppDatabase.practiceRecords.count(db.db), beforeRecords);
    await File('${output.path}/history.png')
        .writeAsBytes((await NativeInkView.captureWindow())!);
    debugPrint(
      'HISTORY_QA composerUnfocused=true openedWithoutModel=true cropInk=true session=${panel.sessionId}',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await db.db.close();
    router.dispose();
  });
}
