import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/data/selection_reader.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/ask/presentation/circle_ask_panel.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/circle/circle_capture.dart';
import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/history/conversation_entry.dart';
import 'package:aiclass_pad/shared/history/conversation_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart' hide Finder;

import '../../circle_ask_test.dart' show circle, snapshot;
import '../../support/app_harness.dart';

class _Ask extends MockAskRepository {
  int starts = 0, restores = 0, sends = 0;
  bool available = true;
  String? sentSession;
  AskContext? startedContext;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    starts++;
    startedContext = context;
    return super.startSession(
      sessionId: sessionId,
      question: question,
      context: context,
    );
  }

  @override
  Future<bool> restore({
    required String sessionId,
    required String question,
    required AskContext context,
    required List<StudentInput> history,
  }) {
    restores++;
    if (!available) return Future.value(false);
    return super.restore(
      sessionId: sessionId,
      question: question,
      context: context,
      history: history,
    );
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    if (!available) return Stream.error(StateError('unexpected stale runtime'));
    sends++;
    sentSession = sessionId;
    return super.sendInput(
      sessionId: sessionId,
      input: input,
      eventId: eventId,
    );
  }
}

class _Reader extends SelectionReader {
  _Reader() : super(Dio(), mock: true);
  @override
  Future<String?> read(
    Uint8List image,
    String source,
    CancelToken cancel,
  ) async => r'$x^2+\frac{1}{2}$';
}

Future<List<ConversationEntry>> storeRows(AppHarness h) =>
    h.container.read(conversationStoreProvider).watch().first;

Future<void> proof(WidgetTester tester, String name) async {
  if (!const bool.fromEnvironment('CONVERSATION_VISUAL_PROOF')) return;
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
  await tester.pump();
  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      view.paintBounds,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('/tmp/conversation-$name.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

Future<void> seedChat(
  AppHarness h,
  String id,
  String title, {
  bool closed = false,
}) async {
  final session = TutorSession(
    id: id,
    problem: Problem(id: 'p-$id', grade: Grade.grade8, stem: title),
    phase: closed ? TutorPhase.completed : TutorPhase.strategy,
    turns: [
      TutorTurn(
        id: '$id-q',
        role: TurnRole.student,
        input: StudentInput.text(text: title),
        displayText: title,
      ),
      TutorTurn(
        id: '$id-a',
        role: TurnRole.tutor,
        blocks: [TutorBlock.text(id: '$id-b', markdown: '旧讲解：$title')],
      ),
    ],
    startedAt: DateTime(2026, 10, 22),
  );
  final store = h.container.read(conversationStoreProvider);
  await store.save(
    ConversationEntry(
      id: id,
      title: title,
      kind: ConversationKind.ask,
      startedAt: session.startedAt,
      updatedAt: session.startedAt,
      payload: session.toJson(),
      context: const AskContext(
        grade: Grade.grade8,
        textbook: TextbookEdition.pep,
      ).toJson(),
      closed: closed,
      binding: store.binding,
    ),
    epoch: h.database.learningEpoch,
  );
}

class _FailOnceAsk extends _Ask {
  final runtimeIds = <String>[];
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    runtimeIds.add(sessionId);
    if (runtimeIds.length == 1) return Stream.error(StateError('offline'));
    return super.startSession(
      sessionId: sessionId,
      question: question,
      context: context,
    );
  }
}

class _SlowAsk extends _Ask {
  final response = StreamController<TutorEvent>();
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    starts++;
    startedContext = context;
    return response.stream;
  }

  void finish() {
    response.add(const TutorEvent.turnStarted(turnId: 'slow-a'));
    response.add(
      const TutorEvent.blockCompleted(
        turnId: 'slow-a',
        block: TutorBlock.text(id: 'slow-b', markdown: '只属于甲的回复'),
      ),
    );
    response.add(
      const TutorEvent.turnCompleted(
        turnId: 'slow-a',
        phase: TutorPhase.strategy,
        awaiting: AwaitingInput(),
        hint: HintState(),
      ),
    );
    unawaited(response.close());
  }
}

void main() {
  testWidgets('300 条会话按需构建，能滚到最后一条并点开', (tester) async {
    final h = AppHarness(tester);
    await h.start(size: const Size(480, 900), demoData: false);
    try {
      await tester.runAsync(() async {
        for (var i = 0; i < 300; i++) {
          await seedChat(h, 'lazy-$i', '历史问题 $i', closed: true);
        }
      });
      final rows = (await tester.runAsync(() => storeRows(h)))!;
      expect(rows, hasLength(300));
      final last = rows.last;
      final lastRow = find.byKey(ValueKey('history-${last.id}'));
      h.go(AppRoutes.conversations);
      await h.settle();
      expect(
        find.byType(AppListTile).evaluate().length,
        inExclusiveRange(0, 40),
      );
      expect(lastRow, findsNothing);
      await tester.scrollUntilVisible(
        lastRow,
        600,
        scrollable: find.byType(Scrollable).last,
        maxScrolls: 400,
      );
      expect(lastRow.hitTestable(), findsOneWidget);
      await tester.tap(lastRow);
      await h.settle();
      expect(find.byKey(ValueKey('messages-${last.id}')), findsOneWidget);
      expect(find.text('旧讲解：${last.title}'), findsOneWidget);
      expect(find.byType(EditableText), findsOneWidget);
      expect(tester.takeException(), isNull);
    } finally {
      await h.finish();
    }
  });

  testWidgets('发送失败后重试保留同一条消息和运行编号', (tester) async {
    final ask = _FailOnceAsk();
    final h = AppHarness(tester);
    await h.start(
      demoData: false,
      overrides: [askRepositoryProvider.overrideWithValue(ask)],
    );
    try {
      await tester.runAsync(() => seedChat(h, 'retry', '原问题', closed: true));
      h.go(AppRoutes.conversation('retry'));
      await h.settle();
      await tester.enterText(find.byType(EditableText), '再说一下');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await h.settle();
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await h.settle(30);
      expect(ask.runtimeIds.length, 2);
      expect(ask.runtimeIds[0], ask.runtimeIds[1]);
      final rows = (await tester.runAsync(() => storeRows(h)))!;
      final saved = TutorSession.fromJson(rows.single.payload);
      expect(saved.turns.where((t) => t.displayText == '再说一下'), hasLength(1));
    } finally {
      await h.finish();
    }
  });

  testWidgets('窄窗会话直接输入并返回列表，字体放大不溢出', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final h = AppHarness(tester);
    await h.start(size: const Size(480, 900), demoData: false);
    try {
      await tester.runAsync(() => seedChat(h, 'narrow', '窄窗的问题', closed: true));
      h.go(AppRoutes.conversations);
      await h.settle();
      await tester.tap(find.byKey(const ValueKey('history-narrow')));
      await h.settle();
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.text('继续对话'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(AppIcons.arrowBack).first);
      await h.settle();
      expect(find.byKey(const ValueKey('history-narrow')), findsOneWidget);
    } finally {
      await h.finish();
    }
  });

  testWidgets('普通会话：切换保留草稿，关闭的会话直接输入，回复仍追加原记录', (tester) async {
    final ask = _Ask();
    final h = AppHarness(tester);
    await h.start(
      demoData: false,
      overrides: [askRepositoryProvider.overrideWithValue(ask)],
    );
    try {
      await tester.runAsync(() async {
        await seedChat(h, 'a', '问题甲', closed: true);
        await seedChat(h, 'b', '问题乙');
      });
      h.go(AppRoutes.conversations);
      await h.settle();
      await tester.tap(find.byKey(const ValueKey('history-a')));
      await h.settle();
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.text('继续对话'), findsNothing);
      expect(ask.starts, 0);
      await proof(tester, 'desktop');
      await tester.enterText(find.byType(EditableText), '甲的草稿');
      await tester.tap(find.byKey(const ValueKey('history-b')));
      await h.settle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '',
      );
      await tester.enterText(find.byType(EditableText), '乙的草稿');
      await tester.tap(find.byKey(const ValueKey('history-a')));
      await h.settle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '甲的草稿',
      );
      await tester.tap(find.byIcon(AppIcons.send));
      await h.settle(30);
      expect(ask.starts, 1);
      expect(
        ask.startedContext!.conversation.map((m) => m.content),
        contains('旧讲解：问题甲'),
      );
      final rows = (await tester.runAsync(() => storeRows(h)))!;
      expect(rows.length, 2);
      final saved = TutorSession.fromJson(
        rows.singleWhere((r) => r.id == 'a').payload,
      );
      expect(saved.turns.where((t) => t.displayText == '甲的草稿'), hasLength(1));
      await tester.tap(find.byKey(const ValueKey('history-b')));
      await h.settle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '乙的草稿',
      );
      expect(find.text('甲的草稿'), findsNothing);
    } finally {
      await h.finish();
    }
  });

  testWidgets('切换会话后甲的回复继续保存，不显示到乙', (tester) async {
    final ask = _SlowAsk();
    final h = AppHarness(tester);
    await h.start(
      demoData: false,
      overrides: [askRepositoryProvider.overrideWithValue(ask)],
    );
    try {
      await tester.runAsync(() async {
        await seedChat(h, 'a', '问题甲', closed: true);
        await seedChat(h, 'b', '问题乙');
      });
      h.go(AppRoutes.conversations);
      await h.settle();
      await tester.tap(find.byKey(const ValueKey('history-a')));
      await h.settle();
      await tester.enterText(find.byType(EditableText), '解释甲');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await h.settle();
      await tester.tap(find.byKey(const ValueKey('history-b')));
      await h.settle();
      ask.finish();
      await h.settle();
      expect(find.text('只属于甲的回复'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('history-a')));
      await h.settle();
      expect(find.text('只属于甲的回复'), findsOneWidget);
      expect(ask.starts, 1);
    } finally {
      await h.finish();
    }
  });

  testWidgets('新建会话即能输入，发送后留在同一条记录', (tester) async {
    final h = AppHarness(tester);
    await h.start(demoData: false);
    try {
      h.go(AppRoutes.conversations);
      await h.settle();
      await tester.tap(find.text('新建对话').first);
      await h.settle();
      await tester.enterText(find.byType(EditableText), '新问题');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await h.settle(30);
      final rows = (await tester.runAsync(() => storeRows(h)))!;
      expect(rows, hasLength(1));
      expect(rows.single.title, '新问题');
      expect(find.byKey(ValueKey('history-${rows.single.id}')), findsOneWidget);
    } finally {
      await h.finish();
    }
  });

  testWidgets(
    'expired conversation opens with input and sends with the saved context',
    (tester) async {
      final ask = _Ask();
      final h = AppHarness(tester);
      await h.start(
        demoData: false,
        overrides: [askRepositoryProvider.overrideWithValue(ask)],
      );
      try {
        h.go(AppRoutes.ask);
        await h.settle();
        await tester.enterText(find.byType(EditableText), '为什么通分');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await h.settle(30);
        h.go(AppRoutes.conversations);
        await h.settle();
        final rows = await tester.runAsync(
          () => h.container.read(conversationStoreProvider).watch().first,
        );
        final id = rows!.single.id;
        ask.available = false;
        h.go(AppRoutes.askHistory(id));
        await h.settle();
        expect(
          ask.restores,
          0,
          reason: 'opening a conversation does not call the model',
        );
        expect(ask.starts, 1);
        expect(find.byType(EditableText), findsOneWidget);
        await tester.enterText(find.byType(EditableText), '再解释一下');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await h.settle(30);
        expect(ask.restores, 1);
        expect(ask.starts, 2);
        expect(ask.startedContext!.conversation, isNotEmpty);
        expect(ask.startedContext!.material, '为什么通分');
        expect((await tester.runAsync(() => storeRows(h)))!.length, 1);
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    },
  );
  testWidgets(
    'opening history is free of model calls; sending resumes the conversation',
    (tester) async {
      final ask = _Ask();
      final h = AppHarness(tester);
      await h.start(
        demoData: false,
        overrides: [askRepositoryProvider.overrideWithValue(ask)],
      );
      try {
        h.go(AppRoutes.ask);
        await h.settle();
        await tester.enterText(find.byType(EditableText), '为什么要先通分？');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await h.settle(30);
        h.go(AppRoutes.conversations);
        await h.settle();
        expect(find.text('为什么要先通分？'), findsOneWidget);
        final store = h.container.read(conversationStoreProvider);
        final rows = await tester.runAsync(() => store.watch().first);
        final id = rows!.single.id;
        h.go(AppRoutes.conversation(id));
        await h.settle();
        expect(find.byType(EditableText), findsOneWidget);
        expect(ask.starts, 1);
        expect(ask.restores, 0);
        expect(
          await tester.runAsync(
            () => AppDatabase.practiceRecords.count(h.database.db),
          ),
          0,
        );
        expect(find.text('继续对话'), findsNothing);
        await tester.enterText(find.byType(EditableText), '换个例子解释');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await h.settle();
        expect(ask.restores, 1);
        expect(ask.sends, 1);
        expect(ask.sentSession, id);
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    },
  );

  testWidgets(
    'circle crop and formula survive close and are shown inside archived dialogue',
    (tester) async {
      final h = AppHarness(tester);
      await h.start(
        demoData: false,
        overrides: [
          circleSnapshotProvider.overrideWithValue((_) => snapshot()),
          selectionReaderProvider.overrideWithValue(_Reader()),
        ],
      );
      try {
        await tester.tap(find.byKey(const ValueKey('circle-ask-entry')));
        await h.settle();
        await circle(tester);
        await h.settle(40);
        final panel = tester.widget<CircleAskPanel>(
          find.byType(CircleAskPanel),
        );
        final id = panel.sessionId;
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await h.settle();
        final saved = await tester.runAsync(
          () => h.container.read(conversationStoreProvider).get(id),
        );
        expect(saved!.kind, ConversationKind.circle);
        final path = saved.origin['imagePath'] as String;
        final file = await tester.runAsync(
          () => h.container.read(problemImageStoreProvider).resolve(path),
        );
        expect(file!.existsSync(), isTrue);
        h.go(AppRoutes.conversation(id));
        await h.settle();
        expect(find.byType(Image), findsWidgets);
        expect(find.text('当时圈选的内容'), findsOneWidget);
        expect(find.byType(EditableText), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    },
  );

  testWidgets(
    'reviewing an unrecorded completed lesson never invokes completion bookkeeping',
    (tester) async {
      final h = AppHarness(tester);
      await h.start(demoData: false);
      try {
        final sessions = h.container.read(tutorSessionRepositoryProvider);
        final session = await tester.runAsync(
          () => sessions.create(const Problem(id: 'p', stem: r'计算 $2+3$')),
        );
        await tester.runAsync(
          () => sessions.save(
            session!.copyWith(
              outcome: const SessionOutcome(
                solved: true,
                hintsUsed: 0,
                maxHintLevel: 0,
                wrongAttempts: 0,
              ),
              completedAt: DateTime(2026, 10, 22),
            ),
          ),
        );
        h.go(AppRoutes.conversation(session!.id));
        await h.settle();
        expect(find.text('继续对话'), findsNothing);
        expect(find.byType(EditableText), findsOneWidget);
        expect(
          (await tester.runAsync(() => sessions.get(session.id)))!
              .completionRecorded,
          isFalse,
        );
        expect(
          await tester.runAsync(
            () => AppDatabase.practiceRecords.count(h.database.db),
          ),
          0,
        );
        expect(
          await tester.runAsync(
            () => AppDatabase.kpMastery.count(h.database.db),
          ),
          0,
        );
        await tester.enterText(find.byType(EditableText), '再解释一下刚才那一步');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await h.settle(30);
        expect(
          (await tester.runAsync(() => sessions.get(session.id)))!
              .completionRecorded,
          isFalse,
        );
        expect(
          await tester.runAsync(
            () => AppDatabase.practiceRecords.count(h.database.db),
          ),
          0,
        );
        expect(
          await tester.runAsync(
            () => AppDatabase.kpMastery.count(h.database.db),
          ),
          0,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    },
  );
}
