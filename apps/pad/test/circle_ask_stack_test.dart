// 圈选与路由栈（docs/product/features/circle-ask.md「正确性约束」）：
// 被盖住的页面不进背景、讲题压在练习页上仍续接原会话、内容换了主人时旧识别结果不再发起答疑。
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/ask/presentation/circle_ask_panel.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:aiclass_pad/shared/circle/circle_source.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/app_harness.dart';

class _Reader extends SelectionReader {
  _Reader() : super(Dio(), mock: true);
  Completer<String?>? gate;
  int calls = 0;
  @override
  Future<String?> read(Uint8List image, String source, CancelToken cancel) {
    calls++;
    return gate?.future ?? Future.value('x + 3');
  }
}

class _Ask extends MockAskRepository {
  AskContext? received;
  int starts = 0;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) async* {
    starts++;
    received = context;
    yield const TutorEvent.turnStarted(turnId: 'p');
    yield const TutorEvent.blockCompleted(
      turnId: 'p',
      block: TutorBlock.text(id: 'p-text', markdown: 'ok'),
    );
    yield const TutorEvent.turnCompleted(
      turnId: 'p',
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

List<String> _registered(WidgetTester tester) => tester
    .widget<CircleRegistryScope>(find.byType(CircleRegistryScope).first)
    .registry
    .snapshot()
    .map((r) => r.content.id)
    .toList();

Widget _page(String id, String text, {double left = 200, double top = 200}) =>
    AppScaffold(
      showHeader: false,
      body: Stack(
        children: [
          Positioned(
            left: left,
            top: top,
            width: 200,
            height: 200,
            child: CircleSource(
              content: CircleContent(id: id, text: text),
              child: Text('PAGE $id'),
            ),
          ),
        ],
      ),
    );

void main() {
  // 页面 B 压在页面 A 上：A 还挂在树里，位置是上次布局的旧位置。圈在 B 的上面，或者圈在 A 原来的位置，
  // 看不见的 A 都不能进背景。
  for (final sameSpot in [true, false]) {
    testWidgets(
      'a covered page never becomes background, B overlaps A=$sameSpot',
      (tester) async {
        final ask = _Ask();
        final router = GoRouter(
          initialLocation: '/home',
          routes: [
            GoRoute(
              path: '/home',
              builder: (c, s) => _page('A', 'TEXT OF PAGE A (COVERED)'),
            ),
            GoRoute(
              path: '/second',
              builder: (c, s) => _page(
                'B',
                'TEXT OF PAGE B (TOP)',
                left: sameSpot ? 200 : 700,
                top: sameSpot ? 200 : 500,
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
          unawaited(router.push('/second'));
          await h.settle();
          expect(_registered(tester), ['B']);
          await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
          await h.settle();
          await _circle(tester);
          await h.settle(30);
          final context = ask.received?.selection?.contextText;
          expect(context, isNotNull, reason: '圈选应该发起了答疑');
          expect(context, isNot(contains('COVERED')));
          expect(context, sameSpot ? 'TEXT OF PAGE B (TOP)' : isEmpty);
        } finally {
          await h.finish();
          router.dispose();
        }
      },
    );
  }

  // 真实的入口都是 push：练习页 → 讲题页，练习页留在栈里。讲题里圈选仍要续接原讲题会话。
  testWidgets('tutor pushed over practice still continues the tutor session', (
    tester,
  ) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [circleSnapshotProvider.overrideWithValue((_) => _snapshot())],
    );
    try {
      final demo = await tester.runAsync(
        () => h.container.read(demoContentProvider.future),
      );
      final session = await tester.runAsync(
        () => h.container
            .read(tutorSessionRepositoryProvider)
            .create(demo!.byId('demo-discount')!.problem),
      );
      final entry = mockBank.firstWhere((e) => e.id == 'mock-rat-3');
      unawaited(
        h.container
            .read(practiceFlowProvider.notifier)
            .start(
              PracticeSetPlan(
                id: 'stack-set',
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
      unawaited(
        h.container.read(appRouterProvider).push(AppRoutes.tutor(session!.id)),
      );
      await h.settle(45);
      expect(
        _registered(tester),
        isNot(contains(startsWith('practice:'))),
        reason: '被讲题页盖住的练习题不在注册表里',
      );
      final before = h.container
          .read(tutorControllerProvider(session.id))
          .session!;
      await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
      await h.settle();
      await _circle(tester, center: const Offset(230, 260), radius: 80);
      await h.settle(45);
      final after = h.container
          .read(tutorControllerProvider(session.id))
          .session!;
      final input = after.turns.where((t) => t.input != null).lastOrNull?.input;
      expect(after.turns.length, greaterThan(before.turns.length));
      expect(input, isA<CommandInput>());
      expect(find.byType(CircleAskPanel), findsNothing, reason: '不再另开一个答疑会话');
    } finally {
      await h.finish();
    }
  });

  // 识别进行中内容换了主人（同一页面、登记的内容 id 变了）：旧识别结果不能再发起答疑。
  testWidgets('a content owner change while reading starts no ask', (
    tester,
  ) async {
    final text = ValueNotifier('OLD');
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, state) => ValueListenableBuilder(
            valueListenable: text,
            builder: (context, value, child) => AppScaffold(
              body: CircleSource(
                content: CircleContent(id: 'problem:$value', text: value),
                child: SizedBox.expand(child: Text(value)),
              ),
            ),
          ),
        ),
      ],
    );
    final reader = _Reader()..gate = Completer<String?>();
    final ask = _Ask();
    final h = AppHarness(tester);
    await h.start(
      overrides: [
        appRouterProvider.overrideWithValue(router),
        circleSnapshotProvider.overrideWithValue((_) => _snapshot()),
        selectionReaderProvider.overrideWithValue(reader),
        askRepositoryProvider.overrideWithValue(ask),
      ],
    );
    try {
      await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
      await h.settle();
      await _circle(tester);
      await h.settle();
      expect(reader.calls, 1);
      text.value = 'NEW';
      await h.settle();
      reader.gate!.complete('OLD-TRANSCRIPT');
      await h.settle(40);
      expect(ask.starts, 0, reason: '旧识别结果不应再发起答疑');
      expect(
        find.byKey(const ValueKey('circle-capsule-reselect')),
        findsNothing,
      );
    } finally {
      await h.finish();
      text.dispose();
      router.dispose();
    }
  });
}
