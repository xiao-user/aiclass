import 'dart:async';

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_controller.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_reading.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_ink_reader.dart';
import '../../support/pad_actions.dart';

class _QuietTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final inputs = <StudentInput>[];
  final events = StreamController<TutorEvent>.broadcast();

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => events.stream;

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    inputs.add(input);
    return events.stream;
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}

  @override
  Future<void> cancel(String sessionId) async {}

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}
}

/// 讲题页草稿纸里的「当新题问」（docs/product/features/tutor.md「当新题问」）：
/// 把这张纸上的笔迹带去「手写提问」页，识别仍由学生在那里点；原来的讲题会话和草稿纸都不动。
void main() {
  late FakeInkReader reader;
  late _QuietTutor tutor;
  late String sessionId;

  setUp(() {
    reader = FakeInkReader();
    tutor = _QuietTutor();
  });

  Future<AppHarness> open(
    WidgetTester tester, {
    required Size size,
    bool finished = false,
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [
        tutorRepositoryProvider.overrideWithValue(tutor),
        inkReaderProvider.overrideWithValue(reader),
      ],
    );
    final repository = h.container.read(tutorSessionRepositoryProvider);
    final session = await tester.runAsync(() async {
      final created = await repository.create(
        const Problem(id: 'ask-new', stem: '解方程 2x+3=7'),
      );
      final waiting = created.copyWith(
        turns: const [
          TutorTurn(
            id: 'question',
            role: TurnRole.tutor,
            blocks: [
              TutorBlock.question(id: 'q', markdown: '先把 3 移到右边，写下这一步。'),
            ],
          ),
        ],
        awaiting: const AwaitingInput(kind: AwaitingKind.text),
        phase: finished ? TutorPhase.completed : created.phase,
        outcome: finished
            ? const SessionOutcome(
                solved: true,
                hintsUsed: 0,
                maxHintLevel: 0,
                wrongAttempts: 0,
              )
            : null,
      );
      await repository.save(waiting);
      return waiting;
    });
    sessionId = session!.id;
    h.go(AppRoutes.tutor(sessionId));
    await h.settle(24);
    return h;
  }

  InkController pad(WidgetTester tester) =>
      tester.widget<ScratchpadLayer>(find.byType(ScratchpadLayer)).controller!;

  Future<void> openPad(AppHarness h) async {
    await h.tester.tap(find.byType(AppFab));
    await h.settle(10);
  }

  /// 在草稿纸上写下一笔（坐标是草稿纸的画布坐标）。
  Future<void> write(
    AppHarness h,
    String id,
    List<(double, double)> points,
  ) async {
    pad(h.tester)
        .commitStroke(id, [for (final (x, y) in points) InkPoint(x, y, 0.5)]);
    await h.tester.pump();
  }

  InkController handwriteCanvas(WidgetTester tester) =>
      tester.widget<InkSurface>(find.byType(InkSurface)).controller;

  for (final size in [const Size(1180, 820), const Size(834, 1194)]) {
    testWidgets('$size：点「当新题问」进手写提问页，笔迹已在画布上；草稿纸收起，什么都没发出去', (tester) async {
      final h = await open(tester, size: size);
      await openPad(h);
      await write(h, 's1', [(100, 100), (260, 100)]);
      await write(h, 's2', [(100, 160), (200, 220)]);

      await tester.tap(padAction('当新题问'));
      await h.settle(12);

      expect(h.location, AppRoutes.handwrite);
      final ink = handwriteCanvas(tester);
      expect(ink.strokes.map((s) => s.id), ['s1', 's2']);
      expect(ink.strokes.first.points.map((p) => (p.x, p.y)), [
        (100, 100),
        (260, 100),
      ]);
      expect(
        tester.widget<AppTrayButton>(padAction('识别')).onPressed,
        isNotNull,
        reason: '学生在这里点「识别」才会走识别流程',
      );
      expect(tutor.inputs, isEmpty, reason: '没有给原来的讲题会话发任何东西');
      expect(reader.requests, isEmpty, reason: '点「当新题问」本身不识别、不上传');
      await h.finish();
    });
  }

  testWidgets('从手写提问页返回：回到原来的讲题页，草稿纸收着，笔迹还在这张纸上', (tester) async {
    final h = await open(tester, size: const Size(1180, 820));
    await openPad(h);
    await write(h, 's1', [(100, 100), (260, 100)]);
    await tester.tap(padAction('当新题问'));
    await h.settle(12);
    expect(h.location, AppRoutes.handwrite);

    h.container.read(appRouterProvider).pop();
    await h.settle(12);

    expect(h.location, AppRoutes.tutor(sessionId));
    expect(find.byType(AppFloatingPanel), findsNothing, reason: '回来时草稿纸是收起的');
    expect(pad(tester).strokes.map((s) => s.id), ['s1'], reason: '这张纸上原样留着');
    expect(tutor.inputs, isEmpty);
    await h.finish();
  });

  testWidgets('在手写提问页擦掉带来的笔迹，不影响原来的草稿纸', (tester) async {
    final h = await open(tester, size: const Size(1180, 820));
    await openPad(h);
    await write(h, 's1', [(100, 100), (260, 100)]);
    await tester.tap(padAction('当新题问'));
    await h.settle(12);

    handwriteCanvas(tester).clear();
    await tester.pump();
    h.container.read(appRouterProvider).pop();
    await h.settle(12);

    expect(pad(tester).strokes, hasLength(1));
    await h.finish();
  });

  testWidgets('草稿比手写提问的画布大：缩小放进去，一笔都不出界', (tester) async {
    final h = await open(tester, size: const Size(1180, 820));
    await openPad(h);
    await write(h, 'big', [(0, 0), (4000, 2500)]);

    await tester.tap(padAction('当新题问'));
    await h.settle(12);

    final size = tester.getSize(find.byType(InkSurface));
    final points = handwriteCanvas(tester).strokes.single.points;
    expect(points.first.x, 16);
    expect(points.first.y, 16);
    expect(points.last.x, lessThanOrEqualTo(size.width - 16 + 0.001));
    expect(points.last.y, lessThanOrEqualTo(size.height - 16 + 0.001));
    await h.finish();
  });

  testWidgets('草稿纸是空的：「当新题问」不可点', (tester) async {
    final h = await open(tester, size: const Size(1180, 820));
    await openPad(h);
    expect(tester.widget<AppTrayButton>(padAction('当新题问')).onPressed, isNull);
    await h.finish();
  });

  testWidgets('讲完了也能用：没有「识别」，但还可以把草稿当新题问', (tester) async {
    final h = await open(tester, size: const Size(1180, 820), finished: true);
    await tester.tap(find.bySemanticsLabel('拖动调整讲题结束面板高度'));
    await h.settle(6);
    await openPad(h);
    expect(padAction('识别'), findsNothing);
    expect(padAction('当新题问'), findsOneWidget);

    await write(h, 's1', [(100, 100), (260, 100)]);
    await tester.tap(padAction('当新题问'));
    await h.settle(12);
    expect(h.location, AppRoutes.handwrite);
    expect(handwriteCanvas(tester).strokes, hasLength(1));
    await h.finish();
  });
}
