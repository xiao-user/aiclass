import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/ask/presentation/circle_ask_panel.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:aiclass_pad/shared/circle/circle_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sembast/sembast.dart';

import 'support/app_harness.dart';

class _Reader extends SelectionReader {
  _Reader() : super(Dio(), mock: true);
  Completer<String?>? gate;
  CancelToken? token;
  int calls = 0;
  @override
  Future<String?> read(Uint8List image, String source, CancelToken cancel) {
    calls++;
    token = cancel;
    return gate?.future ?? Future.value('x + 3');
  }
}

class _Ask extends MockAskRepository {
  AskContext? received;
  Completer<void>? gate;
  String reply = '请先说明你想理解哪个运算。';
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) async* {
    received = context;
    yield const TutorEvent.turnStarted(turnId: 'audit');
    if (gate != null) await gate!.future;
    yield TutorEvent.blockCompleted(
      turnId: 'audit',
      block: TutorBlock.text(id: 'audit-text', markdown: reply),
    );
    yield const TutorEvent.turnCompleted(
      turnId: 'audit',
      phase: TutorPhase.strategy,
      awaiting: AwaitingInput(),
      hint: HintState(available: false),
    );
  }
}

Future<ui.Image> _snapshot() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const Color(0xfffafafa), ui.BlendMode.src);
  final picture = recorder.endRecording();
  final image = await picture.toImage(1180, 820);
  picture.dispose();
  return image;
}

Future<void> _circle(
  WidgetTester tester, {
  Offset center = const Offset(300, 300),
  double radius = 100,
}) async {
  final stroke = await tester.startGesture(center + Offset(radius, 0));
  for (var i = 1; i <= 60; i++) {
    await stroke.moveTo(
      center +
          Offset(math.cos(i * math.pi / 30), math.sin(i * math.pi / 30)) *
              radius,
    );
  }
  await stroke.up();
}

Future<void> _begin(AppHarness h) async {
  await h.tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
  await h.settle();
}

Future<Map<String, Object?>> _learning(AppHarness h) => h.tester
    .runAsync(
      () async => <String, Object?>{
        'records': [
          for (final r in await AppDatabase.practiceRecords.find(h.database.db))
            {'key': r.key, ...r.value},
        ],
        'mastery': [
          for (final r in await AppDatabase.kpMastery.find(h.database.db))
            {'key': r.key, ...r.value},
        ],
      },
    )
    .then((v) => v!);

void main() {
  for (final supported in [false, true]) {
    testWidgets('native capture capability gates entry: $supported', (
      tester,
    ) async {
      const channel = MethodChannel('native_ink');
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        return switch (call.method) {
          'isAvailable' => true,
          'canCaptureWindow' => supported,
          _ => throw StateError('unexpected capture'),
        };
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final h = AppHarness(tester);
      // 测试默认按 Android 跑：Android 的入口在真机验证前默认关着（circle_android_gate_test.dart），这里打开它
      await h.start(
        overrides: [circleAndroidCaptureProvider.overrideWithValue(true)],
      );
      try {
        expect(
          find.byKey(const ValueKey('circle-ask-entry')),
          supported ? findsOneWidget : findsNothing,
        );
        expect(calls, contains('canCaptureWindow'));
        expect(calls, isNot(contains('captureWindow')));
      } finally {
        await h.finish();
      }
    });
  }

  for (final page in [
    AppRoutes.settings,
    AppRoutes.parentGate,
    AppRoutes.capture,
  ]) {
    testWidgets(
      'pushed restricted page remains restricted after resize: $page',
      (tester) async {
        final h = AppHarness(tester);
        await h.start();
        try {
          final router = h.container.read(appRouterProvider);
          unawaited(router.push(page));
          await h.settle();
          expect(h.location, page);
          tester.view.physicalSize = const Size(1170, 820);
          await h.settle();
          expect(find.byKey(const ValueKey('circle-ask-entry')), findsNothing);
        } finally {
          await h.finish();
        }
      },
    );
    testWidgets('pushing $page cancels a pending read', (tester) async {
      final reader = _Reader()..gate = Completer<String?>();
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
          selectionReaderProvider.overrideWithValue(reader),
        ],
      );
      try {
        await _begin(h);
        await _circle(tester);
        await h.settle();
        expect(reader.calls, 1);
        unawaited(h.container.read(appRouterProvider).push(page));
        await h.settle();
        expect(reader.token?.isCancelled, isTrue);
        reader.gate!.complete('OLD PAGE');
        await h.settle();
        expect(find.byType(CircleAskPanel), findsNothing);
        expect(find.byKey(const ValueKey('circle-ask-entry')), findsNothing);
      } finally {
        await h.finish();
      }
    });
  }

  testWidgets('selection source identifies pushed page rather than prior URL', (
    tester,
  ) async {
    final ask = _Ask();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
        selectionReaderProvider.overrideWithValue(_Reader()),
        askRepositoryProvider.overrideWithValue(ask),
      ],
    );
    try {
      unawaited(h.container.read(appRouterProvider).push(AppRoutes.ask));
      await h.settle();
      expect(h.location, AppRoutes.ask);
      await _begin(h);
      await _circle(tester);
      await h.settle(30);
      expect(ask.received?.selection?.source, AppRoutes.ask);
    } finally {
      await h.finish();
    }
  });

  for (final duringCapture in [false, true]) {
    testWidgets(
      'same-path new page cancels pending selection, capture=$duringCapture',
      (tester) async {
        final reader = _Reader()..gate = Completer<String?>();
        final capture = Completer<ui.Image>();
        final h = AppHarness(tester);
        await h.start(
          overrides: [
            circleSnapshotProvider.overrideWithValue(
              (_) => duringCapture ? capture.future : _snapshot(),
            ),
            selectionReaderProvider.overrideWithValue(reader),
          ],
        );
        try {
          final router = h.container.read(appRouterProvider);
          unawaited(router.push(AppRoutes.ask));
          await h.settle();
          await _begin(h);
          if (!duringCapture) {
            await _circle(tester);
            await h.settle();
            expect(reader.calls, 1);
          }
          unawaited(router.push(AppRoutes.ask));
          await h.settle();
          if (duringCapture) {
            capture.complete((await tester.runAsync(_snapshot))!);
          } else {
            reader.gate!.complete('OLD PAGE CONTENT');
          }
          await h.settle(30);
          expect(reader.calls, duringCapture ? 0 : 1);
          expect(find.byType(CircleAskPanel), findsNothing);
        } finally {
          await h.finish();
        }
      },
    );
  }

  for (final neighbour in [
    const Rect.fromLTWH(203, 203, 12, 12), // 外接矩形内、多边形外。
    const Rect.fromLTWH(330, 260, 12, 12), // 多边形内，但属于另一题。
    const Rect.fromLTWH(295, 295, 12, 12), // 两道题争用焦点，不能猜背景归属。
  ]) {
    testWidgets('circle excludes unrelated background at $neighbour', (
      tester,
    ) async {
      final ask = _Ask();
      final router = GoRouter(
        initialLocation: '/home',
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => AppScaffold(
              showHeader: false,
              body: CircleSource(
                content: const CircleContent(
                  id: 'parent',
                  text: 'SAME PROBLEM BACKGROUND',
                ),
                child: Stack(
                  children: [
                    const Positioned(
                      left: 260,
                      top: 260,
                      width: 80,
                      height: 80,
                      child: CircleSource(
                        content: CircleContent(
                          id: 'selected',
                          text: 'SELECTED PROBLEM',
                        ),
                        child: Text('SELECTED'),
                      ),
                    ),
                    // In the lasso bounding box, entirely outside a radius-100 circle.
                    Positioned(
                      left: neighbour.left,
                      top: neighbour.top,
                      width: neighbour.width,
                      height: neighbour.height,
                      child: const CircleSource(
                        content: CircleContent(
                          id: 'neighbour',
                          text: 'UNRELATED PROBLEM',
                        ),
                        child: Text('B'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          appRouterProvider.overrideWithValue(router),
          circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
          selectionReaderProvider.overrideWithValue(_Reader()),
          askRepositoryProvider.overrideWithValue(ask),
        ],
      );
      try {
        await _begin(h);
        await _circle(tester);
        await h.settle(30);
        if (neighbour.contains(const Offset(300, 300))) {
          expect(ask.received?.selection?.contextText, isEmpty);
        } else {
          expect(
            ask.received?.selection?.contextText,
            contains('SELECTED PROBLEM'),
          );
          expect(
            ask.received?.selection?.contextText,
            contains('SAME PROBLEM BACKGROUND'),
          );
        }
        expect(
          ask.received?.selection?.contextText,
          isNot(contains('UNRELATED PROBLEM')),
        );
      } finally {
        await h.finish();
      }
    });
  }

  for (final exposure in ['empty', 'shown', 'cancelled']) {
    final helpShown = exposure == 'shown';
    testWidgets('practice independence follows actual AI exposure: $exposure', (
      tester,
    ) async {
      final ask = _Ask()
        ..reply = exposure != 'empty' ? '计算绝对值时，先看它到零的距离，再把两个距离相加。' : '   '
        ..gate = exposure != 'empty' ? Completer<void>() : null;
      final h = AppHarness(tester);
      await h.start(
        demoData: false,
        overrides: [
          circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
          selectionReaderProvider.overrideWithValue(_Reader()),
          askRepositoryProvider.overrideWithValue(ask),
        ],
      );
      try {
        final entry = mockBank.firstWhere((e) => e.id == 'mock-rat-3');
        final flow = h.container.read(practiceFlowProvider.notifier);
        unawaited(
          flow.start(
            PracticeSetPlan(
              id: 'audit-set',
              kind: PracticeSetKind.chapter,
              focusKp: entry.kp,
              predictedSuccess: .5,
              problems: [
                PlannedProblem(
                  id: entry.id,
                  kpIds: [entry.kp],
                  focusKp: entry.kp,
                  difficulty: entry.difficulty,
                  type: entry.type,
                  role: PlanRole.focus,
                  predicted: .5,
                ),
              ],
            ),
          ),
        );
        h.go(AppRoutes.practiceSession);
        await h.settle(25);
        final before = await _learning(h);
        await _begin(h);
        await _circle(tester);
        await h.settle(30);
        if (helpShown) {
          expect(
            (h.container.read(practiceFlowProvider) as FlowActive).hintLevel,
            0,
          );
          ask.gate!.complete();
          await h.settle(1);
          await tester.pump(const Duration(milliseconds: 70));
          expect(
            (h.container.read(practiceFlowProvider) as FlowActive).hintLevel,
            0,
            reason: 'background generation and the morph are not visible teaching yet',
          );
          await h.settle(10);
          // 图片编码和流交付使用真实异步任务；并行回归时不以固定 pump 次数
          // 代替“回复已经显示”。有界等待这个可观察事件，再核对帮助账本。
          for (
            var frame = 0;
            frame < 80 && find.text(ask.reply).evaluate().isEmpty;
            frame++
          ) {
            await h.settle(1);
          }
        }
        expect(ask.received?.selection?.contextText, contains(entry.stem));
        expect(
          find.text(ask.reply),
          exposure == 'cancelled' ? findsNothing : findsOneWidget,
        );
        expect(
          await _learning(h),
          before,
          reason: 'asking alone does not write learning data',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await h.settle();
        if (ask.gate != null && !ask.gate!.isCompleted) {
          ask.gate!.complete();
        }
        await h.settle();
        flow.select(PlayerAnswer(kind: AnswerKind.number, value: entry.answer));
        unawaited(flow.submit());
        await h.settle(20);
        final saved = await tester.runAsync(
          () => AppDatabase.practiceRecords.find(h.database.db),
        );
        final record = PracticeRecord.fromJson(saved!.single.value);
        expect(
          record.outcome,
          helpShown ? PracticeOutcome.helped : PracticeOutcome.independent,
        );
        expect(record.hintLevel, helpShown ? 1 : 0);
      } finally {
        await h.finish();
      }
    });
  }

  testWidgets(
    'backgrounding and delayed reading do not change any learning fields',
    (tester) async {
      final reader = _Reader()..gate = Completer<String?>();
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
          selectionReaderProvider.overrideWithValue(reader),
        ],
      );
      try {
        final before = await _learning(h);
        await _begin(h);
        await _circle(tester);
        await h.settle();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        reader.gate!.complete('late content');
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await h.settle(25);
        expect(find.byType(CircleAskPanel), findsNothing);
        expect(await _learning(h), before);
      } finally {
        await h.finish();
      }
    },
  );
  testWidgets(
    'reselect ignores the first response and preserves every learning field',
    (tester) async {
      final reader = _Reader()..gate = Completer<String?>();
      final first = reader.gate!;
      final ask = _Ask();
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
          selectionReaderProvider.overrideWithValue(reader),
          askRepositoryProvider.overrideWithValue(ask),
        ],
      );
      try {
        final before = await _learning(h);
        await _begin(h);
        await _circle(tester);
        await h.settle();
        expect(reader.calls, 1);
        await tester.tap(find.byKey(const ValueKey('circle-capsule-reselect')));
        await h.settle();
        reader.gate = Completer<String?>();
        await _circle(tester, center: const Offset(500, 300));
        await h.settle();
        expect(reader.calls, 2);
        first.complete('OLD');
        await h.settle();
        expect(find.byType(CircleAskPanel), findsNothing);
        reader.gate!.complete('NEW');
        await h.settle(25);
        expect(ask.received?.selection?.text, 'NEW');
        expect(await _learning(h), before);
      } finally {
        await h.finish();
      }
    },
  );

  for (final duringRead in [false, true]) {
    testWidgets(
      'changing content owner aborts old selection, reading=$duringRead',
      (tester) async {
        final text = ValueNotifier('OLD');
        final capture = Completer<ui.Image>();
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/home',
              builder: (context, state) => ValueListenableBuilder(
                valueListenable: text,
                builder: (context, value, child) => AppScaffold(
                  body: CircleSource(
                    content: CircleContent(
                      id: duringRead ? 'problem:$value' : 'same-problem',
                      text: value,
                    ),
                    child: SizedBox.expand(child: Text(value)),
                  ),
                ),
              ),
            ),
          ],
        );
        final reader = _Reader()
          ..gate = duringRead ? Completer<String?>() : null;
        final h = AppHarness(tester);
        await h.start(
          overrides: [
            appRouterProvider.overrideWithValue(router),
            circleSnapshotProvider.overrideWithValue(
              (_) => duringRead ? _snapshot() : capture.future,
            ),
            selectionReaderProvider.overrideWithValue(reader),
          ],
        );
        try {
          await _begin(h);
          if (duringRead) {
            await _circle(tester);
            await h.settle();
            expect(reader.calls, 1);
          }
          text.value = 'NEW';
          await h.settle();
          if (duringRead) {
            reader.gate!.complete('OLD');
          } else {
            final image = await tester.runAsync(_snapshot);
            capture.complete(image!);
          }
          await h.settle();
          if (!duringRead) {
            expect(find.text('暂时无法获取当前画面，请稍后再试'), findsOneWidget);
          }
          expect(reader.calls, duringRead ? 1 : 0);
          expect(find.byType(CircleAskPanel), findsNothing);
        } finally {
          await h.finish();
          text.dispose();
          router.dispose();
        }
      },
    );
  }
}
