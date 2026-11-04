import 'dart:async';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/problem_panel.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 由测试手动推送事件的讲题服务：这里只关心页面，AI 不回话。
class _ScriptedTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  var events = StreamController<TutorEvent>();

  Stream<TutorEvent> _next() =>
      (events = StreamController<TutorEvent>()).stream;

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => _next();

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => _next();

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

/// 讲题页的草稿纸：内容区左下角的悬浮按钮 + 盖住内容区的半透明弹层（docs/product/features/tutor.md「草稿纸」）。
void main() {
  const wideSize = Size(1180, 820);
  const portraitSize = Size(800, 1100);
  // 讲题页的内容区自己留 16（题目卡、对话区）
  const margin = AppSpacing.l;

  Future<AppHarness> open(WidgetTester tester, {required Size size}) async {
    final tutor = _ScriptedTutor();
    final h = AppHarness(tester);
    await h.start(
      size: size,
      overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
    );
    final session = await tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .create(const Problem(id: 'p1', stem: r'计算 $1+1$')),
    );
    h.go(AppRoutes.tutor(session!.id));
    await h.settle(10);
    // 第一段讲解到了：等它的时候全屏的过程页盖着整个讲题页（点不到草稿纸），到了才露出讲题页
    tutor.events
      ..add(const TutorEvent.turnStarted(turnId: 't0'))
      ..add(
        const TutorEvent.blockCompleted(
          turnId: 't0',
          block: TutorBlock.text(id: 'b0', markdown: '先读题。'),
        ),
      )
      ..add(
        const TutorEvent.turnCompleted(
          turnId: 't0',
          phase: TutorPhase.understand,
          awaiting: AwaitingInput(kind: AwaitingKind.text),
          hint: HintState(),
        ),
      );
    await h.settle(10);
    return h;
  }

  Rect layerRect(WidgetTester tester) =>
      tester.getRect(find.byType(ScratchpadLayer));
  Rect panelRect(WidgetTester tester) =>
      tester.getRect(find.byType(AppFloatingPanel));

  Future<void> openPad(AppHarness h) async {
    await h.tester.tap(find.byType(AppFab));
    await h.settle(10);
  }

  group('横屏', () {
    testWidgets('左下角一个草稿纸按钮，不再有常驻的草稿纸；题目卡在左栏顶部', (tester) async {
      final h = await open(tester, size: wideSize);
      final layer = layerRect(tester);
      final fab = tester.getRect(find.byType(AppFab));
      expect(tester.widget<AppFab>(find.byType(AppFab)).elevated, isFalse);
      expect(find.text('草稿纸'), findsOneWidget);
      expect(fab.left, layer.left + margin);
      expect(fab.bottom, layer.bottom - margin);
      expect(find.byType(InkSurface), findsNothing);
      expect(find.byType(AppFloatingPanel), findsNothing);
      // 题目卡贴着左栏顶部，没有被草稿纸挤到别处
      expect(
        tester.getRect(find.byType(ProblemCard)).top,
        lessThan(layer.top + 2 * margin),
      );
      await h.finish();
    });

    testWidgets('点开：弹层四边留 16，盖住整个内容区，包括右栏底部的输入区；点「收起」回去', (tester) async {
      final h = await open(tester, size: wideSize);
      final layer = layerRect(tester);
      await openPad(h);

      expect(panelRect(tester), layer.deflate(margin));
      expect(find.byType(InkSurface), findsOneWidget);
      expect(
        tester.widget<InkSurface>(find.byType(InkSurface)).showGrid,
        isFalse,
      );
      final input = tester.getRect(find.byType(EditableText).first);
      expect(
        panelRect(tester).contains(input.center),
        isTrue,
        reason: '横屏：输入区在内容区里，被弹层盖住',
      );

      await tester.tap(find.text('收起'));
      await h.settle(10);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.byType(AppFab), findsOneWidget);
      await h.finish();
    });

    testWidgets('专注区：打开、收起都没有声音和触感', (tester) async {
      final h = await open(tester, size: wideSize);
      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();
      await openPad(h);
      await tester.tap(find.text('收起'));
      await h.settle(10);
      expect(h.feedback.player.played, isEmpty);
      expect(h.feedback.haptics.performed, isEmpty);
      await h.finish();
    });
  });

  group('竖屏', () {
    testWidgets('也是左下角的悬浮按钮；输入区在内容区外面，弹层盖住题目卡和对话区', (tester) async {
      final h = await open(tester, size: portraitSize);
      final layer = layerRect(tester);
      final fab = tester.getRect(find.byType(AppFab));
      expect(fab.left, layer.left + margin);
      expect(fab.bottom, layer.bottom - margin);
      // 输入区在这一层的下面，不被弹层盖住
      final input = tester.getRect(find.byType(EditableText).first);
      expect(input.top, greaterThanOrEqualTo(layer.bottom));

      await openPad(h);
      expect(panelRect(tester), layer.deflate(margin));
      expect(panelRect(tester).bottom, lessThanOrEqualTo(input.top));
      await h.finish();
    });

    testWidgets('弹层开着发一条消息（含快捷回复、给我提示）：弹层自己收起，不盖住 AI 的回复', (tester) async {
      final h = await open(tester, size: portraitSize);
      await openPad(h);
      expect(find.byType(AppFloatingPanel), findsOneWidget);

      await tester.tap(find.text('换个说法'));
      await h.settle(10);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.byType(AppFab), findsOneWidget);
      await h.finish();
    });
  });

  testWidgets('旋转（窗口从横屏变竖屏）：开着的草稿纸还开着，页面结构变了也不闪', (tester) async {
    final h = await open(tester, size: wideSize);
    await openPad(h);
    expect(panelRect(tester), layerRect(tester).deflate(margin));

    tester.view.physicalSize = portraitSize;
    await h.settle(6);
    expect(find.byType(AppFloatingPanel), findsOneWidget);
    expect(panelRect(tester), layerRect(tester).deflate(margin));
    expect(find.byType(AppFab), findsNothing);
    await h.finish();
  });
}
