import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/ask/presentation/circle_ask_panel.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:aiclass_pad/shared/circle/circle_floating_layout.dart';
import 'package:aiclass_pad/shared/circle/circle_floating_surface.dart';
import 'package:aiclass_pad/shared/circle/circle_math.dart';
import 'package:aiclass_pad/shared/circle/circle_selection_glow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';

import 'circle_ask_test.dart' show circle, snapshot;
import 'design_system/design_harness.dart';
import 'support/app_harness.dart';

class _Vision extends SelectionReader {
  _Vision() : super(Dio(), mock: true);
  final gate = Completer<String?>();
  int calls = 0;
  @override
  Future<String?> read(Uint8List image, String source, CancelToken cancel) {
    calls++;
    return gate.future;
  }
}

class _Agent extends MockAskRepository {
  final events = StreamController<TutorEvent>();
  int calls = 0;
  AskContext? context;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    calls++;
    this.context = context;
    return events.stream;
  }
}

Future<void> _proof(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CIRCLE_VISUAL_PROOF')) return;
  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      view.paintBounds,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('/tmp/circle-ui-$name.png')
        .writeAsBytes(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> _fonts(WidgetTester tester) async {
  if (!const bool.fromEnvironment('CIRCLE_VISUAL_PROOF')) return;
  await tester.runAsync(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final entry in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(entry['family'] as String);
      for (final font
          in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });
}

void main() {
  test('fractional keyboard insets never invert panel clamp bounds', () {
    for (var step = 0; step <= 6000; step++) {
      final layout = CircleFloatingLayout(
        viewport: const Size(1180, 820),
        padding: const EdgeInsets.only(top: 32),
        keyboard: EdgeInsets.only(bottom: step / 10),
        anchor: const Rect.fromLTWH(200.3, 200.3, 160, 160),
        textScale: 1,
        offset: const Offset(10000, 10000),
      );
      expect(layout.panel.top, greaterThanOrEqualTo(48));
      expect(layout.panel.bottom, lessThanOrEqualTo(804 - step / 10 + 1e-9));
    }
  });

  for (final route in ['/home', '/home/ask']) {
    testWidgets(
      'keyboard preserves circle composer, draft and session on $route',
      (tester) async {
        final vision = _Vision();
        final agent = _Agent();
        final h = AppHarness(tester);
        await h.start(
          overrides: [
            circleSnapshotProvider.overrideWithValue((_) => snapshot()),
            selectionReaderProvider.overrideWithValue(vision),
            askRepositoryProvider.overrideWithValue(agent),
          ],
        );
        try {
          h.go(route);
          await h.settle();
          await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
          await h.settle();
          await circle(tester);
          vision.gate.complete(
            List.generate(18, (i) => '条件 ${i + 1}：这一项需要保留完整的题意。').join('\n'),
          );
          await h.settle();
          agent.events.add(const TutorEvent.turnStarted(turnId: 'keyboard'));
          agent.events.add(
            const TutorEvent.blockCompleted(
              turnId: 'keyboard',
              block: TutorBlock.text(
                id: 'keyboard-text',
                markdown: '先看每一项的含义。',
              ),
            ),
          );
          agent.events.add(
            const TutorEvent.turnCompleted(
              turnId: 'keyboard',
              phase: TutorPhase.strategy,
              awaiting: AwaitingInput(),
              hint: HintState(available: false),
            ),
          );
          await h.settle();
          final panel = find.byType(CircleAskPanel);
          final frame = find.byKey(const ValueKey('circle-floating-frame'));
          expect(tester.getSize(frame).height, 720);
          final session = tester.widget<CircleAskPanel>(panel).sessionId;
          final list = find.descendant(
            of: panel,
            matching: find.byType(ListView),
          );
          final scroll = tester.widget<ListView>(list).controller!;
          scroll.jumpTo(0);
          await tester.pump();
          final message = find.byKey(
            const ValueKey('circle-selection-message'),
          );
          expect(find.ancestor(of: message, matching: list), findsOneWidget);
          expect(tester.getSize(message).height, greaterThan(120));
          final messageTop = tester.getTopLeft(message).dy;
          scroll.jumpTo(80);
          await tester.pump();
          expect(tester.getTopLeft(message).dy, closeTo(messageTop - 80, .1));
          final field = find.descendant(
            of: panel,
            matching: find.byType(EditableText),
          );
          expect(field, findsOneWidget);
          final state = tester.state<EditableTextState>(field);
          await tester.tap(field);
          await tester.enterText(field, '为什么要这样算');
          final draft = tester.widget<EditableText>(field).controller;
          draft.value = draft.value.copyWith(
            composing: const TextRange(start: 2, end: 4),
          );
          for (final bottom in [100.0, 240.0, 360.0, 240.0, 0.0, 360.0]) {
            tester.view.viewInsets = FakeViewPadding(bottom: bottom);
            await h.settle(2);
            expect(panel, findsOneWidget);
            expect(tester.state<EditableTextState>(field), same(state));
            final input = tester.widget<EditableText>(field);
            expect(input.focusNode.hasFocus, isTrue);
            expect(input.controller.text, '为什么要这样算');
            expect(tester.testTextInput.isVisible, isTrue);
            expect(tester.widget<CircleAskPanel>(panel).sessionId, session);
            expect(agent.calls, 1);
            expect(tester.takeException(), isNull);
          }
          // AI 收住可能恰好发生在学生已聚焦/正在输入时。
          agent.events.add(const TutorEvent.turnStarted(turnId: 'wrap'));
          agent.events.add(
            const TutorEvent.turnCompleted(
              turnId: 'wrap',
              phase: TutorPhase.completed,
              awaiting: AwaitingInput(),
              hint: HintState(available: false),
            ),
          );
          await h.settle();
          expect(tester.state<EditableTextState>(field), same(state));
          expect(tester.widget<EditableText>(field).focusNode.hasFocus, isTrue);
          expect(tester.widget<EditableText>(field).controller.text, '为什么要这样算');
          expect(
            tester.widget<EditableText>(field).controller.value.composing,
            const TextRange(start: 2, end: 4),
          );
        } finally {
          tester.view.resetViewInsets();
          await h.finish();
          unawaited(agent.events.close());
        }
      },
    );
  }

  testWidgets('capsule gently rebounds and enables panel only after 400ms', (
    tester,
  ) async {
    const capsule = Rect.fromLTWH(40, 60, 240, 56);
    const panel = Rect.fromLTWH(40, 60, 480, 500);
    var completions = 0;
    var taps = 0;
    Widget surface(bool expanded) => designApp(
      Stack(
        children: [
          CircleFloatingSurface(
            capsuleRect: capsule,
            panelRect: panel,
            expanded: expanded,
            capsule: const SizedBox.expand(),
            panel: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => taps++,
              child: const SizedBox.expand(),
            ),
            onExpanded: () => completions++,
          ),
        ],
      ),
    );
    final frame = find.byKey(const ValueKey('circle-floating-frame'));
    await tester.pumpWidget(surface(false));
    expect(tester.getRect(frame), capsule);
    await tester.pumpWidget(surface(true));
    await tester.pump(); // Start the animation clock.
    var peakWidth = 0.0;
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 40));
      final width = tester.getSize(frame).width;
      if (width > peakWidth) peakWidth = width;
      await tester.tapAt(const Offset(100, 100));
      expect(taps, 0);
      expect(completions, 0);
    }
    // Independent bounds: a visible but subtle overshoot, under 2% of travel.
    expect(peakWidth, greaterThan(panel.width));
    expect(
      peakWidth - panel.width,
      lessThan((panel.width - capsule.width) * .02),
    );
    await tester.pump(const Duration(milliseconds: 39));
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 0);
    expect(completions, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.getRect(frame), panel);
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
    // Flutter completes the status on the first frame strictly after duration.
    await tester.pump(const Duration(milliseconds: 1));
    expect(completions, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(completions, 1);
  });

  test('formula preview preserves delimited blocks and wraps standalone legacy math only', () {
    expect(
      circleMathSource(r'\frac{1}{2} + x^2 = 3'),
      r'$$\frac{1}{2} + x^2 = 3$$',
    );
    expect(
      circleMathSource(r'原式为 $\frac{1}{2}$，不改写。'),
      r'原式为 $\frac{1}{2}$，不改写。',
    );
    const multiline = '\$\$\n\\frac{x}{2}\n\$\$';
    expect(circleMathSource(multiline), multiline);
    expect(circleMathSource(r'\(x^2\)'), r'$x^2$');
    expect(circleMathSource(r'\[\sqrt{2}\]'), r'$$\sqrt{2}$$');
    expect(circleMathSource('请解释为什么\nx + 3 = 7'), '请解释为什么\n\$\$x + 3 = 7\$\$');
    expect(circleMathSource('not-an-equation'), 'not-an-equation');
  });

  test('panel avoids selection when space exists and clamps dragging above keyboard', () {
    final layout = CircleFloatingLayout(
      viewport: const Size(1180, 820),
      padding: EdgeInsets.zero,
      keyboard: EdgeInsets.zero,
      anchor: const Rect.fromLTWH(150, 180, 160, 160),
      textScale: 1,
    );
    expect(
      layout.panel.overlaps(const Rect.fromLTWH(150, 180, 160, 160)),
      isFalse,
    );
    final narrow = CircleFloatingLayout(
      viewport: const Size(390, 844),
      padding: EdgeInsets.zero,
      keyboard: const EdgeInsets.only(bottom: 300),
      anchor: const Rect.fromLTWH(260, 650, 100, 100),
      textScale: 1.3,
      offset: const Offset(10000, 10000),
    );
    expect(narrow.panel.left, greaterThanOrEqualTo(16));
    expect(narrow.panel.right, lessThanOrEqualTo(374));
    expect(narrow.panel.bottom, lessThanOrEqualTo(528));
    expect(narrow.capsule.bottom, lessThanOrEqualTo(528));
  });

  testWidgets(
    'capsule expands on first content; one toolbar, formula preview and drag keep one session',
    (tester) async {
      final vision = _Vision();
      final agent = _Agent();
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          circleSnapshotProvider.overrideWithValue(
            (boundary) => boundary.toImage(),
          ),
          selectionReaderProvider.overrideWithValue(vision),
          askRepositoryProvider.overrideWithValue(agent),
        ],
      );
      await _fonts(tester);
      try {
        await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
        await h.settle();
        await circle(tester);
        await h.settle();
        expect(
          find.byKey(const ValueKey('circle-thinking-capsule')),
          findsOneWidget,
        );
        expect(find.byType(CircleSelectionGlow), findsOneWidget);
        expect(find.text('用笔或手指圈住不懂的地方，圈完整后抬起即可提问'), findsNothing);
        expect(
          find.byKey(const ValueKey('circle-capsule-reselect')),
          findsOneWidget,
        );
        await _proof(tester, 'capsule');
        vision.gate.complete(r'\frac{1}{2} + x^2 = 3');
        await h.settle();
        expect(agent.calls, 1);
        expect(
          find.byKey(const ValueKey('circle-thinking-capsule')),
          findsOneWidget,
        );
        expect(
          tester.widget<AiStatusLine>(find.byType(AiStatusLine).first).label,
          '正在想怎么讲清楚…',
        );
        agent.events.add(const TutorEvent.turnStarted(turnId: 'first'));
        agent.events.add(
          const TutorEvent.blockCompleted(
            turnId: 'first',
            block: TutorBlock.text(
              id: 'explain',
              markdown: '先看这一行：分数表示二分之一，指数表示平方。',
            ),
          ),
        );
        await h.settle(); // 故意不发 turnCompleted，首段内容就应该展开。
        expect(
          find.byKey(const ValueKey('circle-thinking-capsule')),
          findsNothing,
        );
        expect(find.byType(CircleSelectionGlow), findsNothing);
        expect(find.text('重新圈选'), findsOneWidget);
        expect(find.byType(Math), findsWidgets);
        expect(agent.context?.selection?.text, r'\frac{1}{2} + x^2 = 3');
        expect(
          tester
              .widget<AppFloatingPanel>(
                find.byKey(const ValueKey('circle-floating-frame')),
              )
              .backgroundColor
              ?.a,
          1,
        );
        await _proof(tester, 'panel');
        final frame = find.byKey(const ValueKey('circle-floating-frame'));
        final before = tester.getRect(frame);
        await tester.drag(
          find.byKey(const ValueKey('circle-panel-drag')),
          const Offset(-80, -60),
        );
        await h.settle();
        final after = tester.getRect(frame);
        expect(after.topLeft, before.topLeft + const Offset(-80, -60));
        expect(agent.calls, 1);
        expect(vision.calls, 1);
        // 正文拖动不能移动面板。
        await tester.dragFrom(after.center, const Offset(0, -50));
        await h.settle();
        expect(tester.getRect(frame), after);
        await tester.drag(
          find.byKey(const ValueKey('circle-panel-drag')),
          const Offset(10000, -10000),
        );
        await h.settle();
        expect(tester.getRect(frame).right, lessThanOrEqualTo(1164));
        expect(tester.getRect(frame).top, greaterThanOrEqualTo(16));
        expect(agent.calls, 1);
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
        unawaited(agent.events.close());
      }
    },
  );

  testWidgets(
    'reduced motion opens directly without sweep; failure remains actionable',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final vision = _Vision();
      final agent = _Agent();
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          circleSnapshotProvider.overrideWithValue((_) => snapshot()),
          selectionReaderProvider.overrideWithValue(vision),
          askRepositoryProvider.overrideWithValue(agent),
        ],
      );
      try {
        await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
        await h.settle();
        await circle(tester);
        await h.settle();
        expect(
          find.descendant(
            of: find.byType(CircleSelectionGlow),
            matching: find.byType(CustomPaint),
          ),
          findsNothing,
        );
        vision.gate.completeError(
          const NetworkException('test network failure'),
        );
        await h.settle();
        expect(
          find.byKey(const ValueKey('circle-thinking-capsule')),
          findsNothing,
        );
        expect(find.text('重新圈选'), findsOneWidget);
        expect(find.text('重试'), findsOneWidget);
        expect(agent.calls, 0);
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
        unawaited(agent.events.close());
      }
    },
  );
}
