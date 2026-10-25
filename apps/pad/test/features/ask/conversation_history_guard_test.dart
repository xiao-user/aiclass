// 历史续聊的边界（docs/product/features/conversation-history.md）：
// 不能证明属于当前服务的记录只读、对话页常驻 AI 标识、原题选项跟着公开材料走、
// 等 restore 时清除学习数据后不再外发、首轮被打断仍从开场重试、停止后紧接着发送要等停止请求返回。
import 'dart:async';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/ask/data/ask_providers.dart';
import 'package:aiclass_pad/features/ask/data/mock/mock_ask_repository.dart';
import 'package:aiclass_pad/features/ask/domain/ask_models.dart';
import 'package:aiclass_pad/features/history/presentation/conversation_chat_controller.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/history/conversation_entry.dart';
import 'package:aiclass_pad/shared/history/conversation_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart' hide Finder;

import '../../support/app_harness.dart';

/// 记录每一次对服务的调用；可以卡住 restore / 取消，也可以让第一轮一直不结束。
class _Ask extends MockAskRepository {
  int starts = 0, restores = 0, sends = 0;
  AskContext? startedContext;
  String? startedQuestion;
  Completer<bool>? restoreGate;
  Completer<void>? cancelGate;
  bool holdFirstStart = false;
  final cancelled = <String>[];

  int get calls => starts + restores + sends;

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required String question,
    required AskContext context,
  }) {
    starts++;
    startedContext = context;
    startedQuestion = question;
    if (holdFirstStart && starts == 1) {
      return StreamController<TutorEvent>().stream;
    }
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
    return restoreGate?.future ?? Future.value(true);
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    sends++;
    return super.sendInput(
      sessionId: sessionId,
      input: input,
      eventId: eventId,
    );
  }

  @override
  Future<void> cancel(String sessionId) {
    cancelled.add(sessionId);
    return cancelGate?.future ?? super.cancel(sessionId);
  }
}

TutorTurn _student(String id, String text) => TutorTurn(
  id: id,
  role: TurnRole.student,
  input: StudentInput.text(text: text),
  displayText: text,
);

TutorTurn _answer(String id, String text) => TutorTurn(
  id: id,
  role: TurnRole.tutor,
  blocks: [TutorBlock.text(id: '$id-b', markdown: text)],
);

/// 存一条答疑记录。[unbound] 为真时没有服务归属；否则 [binding] 缺省为当前服务。
Future<void> _seed(
  AppHarness h,
  String id, {
  String title = '原问题',
  String? binding,
  bool unbound = false,
  List<ProblemOption> options = const [],
  List<TutorTurn>? turns,
  bool closed = false,
}) async {
  final store = h.container.read(conversationStoreProvider);
  final session = TutorSession(
    id: id,
    problem: Problem(
      id: 'p-$id',
      grade: Grade.grade8,
      stem: title,
      options: options,
    ),
    phase: TutorPhase.strategy,
    turns: turns ?? [_student('$id-q', title), _answer('$id-a', '旧讲解：$title')],
    startedAt: DateTime(2026, 10, 22),
  );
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
      binding: unbound ? null : binding ?? store.binding,
    ),
    epoch: h.database.learningEpoch,
  );
}

Future<void> _open(AppHarness h, String id) async {
  h.go(AppRoutes.conversation(id));
  await h.settle();
}

Future<void> _type(AppHarness h, WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await h.settle(30);
}

Future<AppHarness> _start(WidgetTester tester, _Ask ask) async {
  final h = AppHarness(tester);
  await h.start(
    demoData: false,
    overrides: [askRepositoryProvider.overrideWithValue(ask)],
  );
  return h;
}

/// 只读：没有输入框、有说明、AI 标识还在、什么都没有发给服务。
void _expectReadOnly(WidgetTester tester, _Ask ask, String id) {
  expect(find.byType(EditableText), findsNothing, reason: '输入框不该出现');
  expect(find.byKey(ValueKey('read-only-$id')), findsOneWidget);
  expect(find.byType(AppTutorAttribution), findsOneWidget);
  expect(ask.calls, 0, reason: '打开一条只读记录不调用服务');
  expect(tester.takeException(), isNull);
}

void main() {
  test('Problem.publicText 是题干加一行一个选项，不含别的', () {
    const problem = Problem(
      id: 'p',
      stem: '下列说法正确的是（　）',
      options: [
        ProblemOption(key: 'A', text: '甲说法'),
        ProblemOption(key: 'B', text: r'乙说法 $x^2$'),
      ],
      knowledgePointIds: ['kp'],
      imagePath: 'problems/p.png',
    );
    expect(problem.publicText, '下列说法正确的是（　）\nA. 甲说法\nB. 乙说法 \$x^2\$');
    expect(const Problem(id: 'q', stem: '只有题干').publicText, '只有题干');
  });

  testWidgets('普通会话常驻 AI 标识，也有输入框和回复', (tester) async {
    final ask = _Ask();
    final h = await _start(tester, ask);
    try {
      await tester.runAsync(() => _seed(h, 'plain'));
      await _open(h, 'plain');
      expect(find.byType(AppTutorAttribution), findsOneWidget);
      expect(find.byType(EditableText), findsOneWidget);
      expect(find.byKey(const ValueKey('read-only-plain')), findsNothing);
      expect(find.textContaining('旧讲解：原问题'), findsOneWidget);
    } finally {
      await h.finish();
    }
  });

  group('不能证明属于当前服务的记录只读', () {
    testWidgets('记录没有服务归属', (tester) async {
      final ask = _Ask();
      final h = await _start(tester, ask);
      try {
        await tester.runAsync(() => _seed(h, 'unbound', unbound: true));
        await _open(h, 'unbound');
        _expectReadOnly(tester, ask, 'unbound');
      } finally {
        await h.finish();
      }
    });

    testWidgets('记录属于别的服务', (tester) async {
      final ask = _Ask();
      final h = await _start(tester, ask);
      try {
        await tester.runAsync(
          () => _seed(h, 'other', binding: 'remote:someone-else'),
        );
        await _open(h, 'other');
        _expectReadOnly(tester, ask, 'other');
      } finally {
        await h.finish();
      }
    });

    testWidgets('只存在于旧讲题库里的旧讲题（这个功能之前的记录）', (tester) async {
      final ask = _Ask();
      final h = await _start(tester, ask);
      try {
        final legacy = TutorSession(
          id: 'legacy',
          problem: const Problem(
            id: 'p-legacy',
            stem: '旧题：下列说法正确的是（　）',
            options: [ProblemOption(key: 'a', text: '旧选项')],
          ),
          phase: TutorPhase.strategy,
          turns: [_student('l-q', '旧提问'), _answer('l-a', '旧讲解')],
          startedAt: DateTime(2026, 10),
        );
        await tester.runAsync<void>(
          () => AppDatabase.tutorSessions
              .record('legacy')
              .put(h.database.db, legacy.toJson()),
        );
        await _open(h, 'legacy');
        _expectReadOnly(tester, ask, 'legacy');
        expect(find.textContaining('旧讲解'), findsOneWidget, reason: '仍然可以回看');
      } finally {
        await h.finish();
      }
    });

    for (final (label, unbound) in [('没有服务归属', true), ('属于别的服务', false)]) {
      testWidgets('绕过界面直接调用控制器，发送和重试也发不出去（$label）', (tester) async {
        final ask = _Ask();
        final h = await _start(tester, ask);
        try {
          await tester.runAsync(() async {
            await _seed(
              h,
              'guard-send',
              unbound: unbound,
              binding: unbound ? null : 'remote:someone-else',
            );
            await _seed(
              h,
              'guard-retry',
              unbound: unbound,
              binding: unbound ? null : 'remote:someone-else',
              turns: [
                _student('r-q', '被打断的问题'),
                const TutorTurn(
                  id: 'r-a',
                  role: TurnRole.tutor,
                  interrupted: true,
                ),
              ],
            );
          });

          await _open(h, 'guard-send');
          final send = h.container.read(
            conversationChatProvider('guard-send').notifier,
          );
          unawaited(send.send('越权发送'));
          await h.settle(30);
          expect(ask.calls, 0);
          final sendError = h.container
              .read(conversationChatProvider('guard-send'))
              .error;
          expect(sendError, isA<ServerException>());
          expect((sendError! as ServerException).code, 'session_not_found');
          unawaited(send.retry());
          await h.settle(30);
          expect(ask.calls, 0, reason: '发送失败后的重试也不能发出');

          await _open(h, 'guard-retry');
          unawaited(
            h.container
                .read(conversationChatProvider('guard-retry').notifier)
                .retry(),
          );
          await h.settle(30);
          expect(ask.calls, 0, reason: '被打断的回复从历史重试，同样要先查服务归属');
          expect(tester.takeException(), isNull);
        } finally {
          await h.finish();
        }
      });
    }
  });

  testWidgets('原题的选项跟着公开材料一起带给答疑', (tester) async {
    final ask = _Ask();
    final h = await _start(tester, ask);
    try {
      await tester.runAsync(
        () => _seed(
          h,
          'options',
          title: '下列说法正确的是（　）',
          options: const [
            ProblemOption(key: 'a', text: '甲说法'),
            ProblemOption(key: 'b', text: '乙说法'),
          ],
          closed: true,
        ),
      );
      await _open(h, 'options');
      await _type(h, tester, '为什么 B 不对');
      expect(ask.starts, 1);
      expect(ask.startedContext!.material, '下列说法正确的是（　）\na. 甲说法\nb. 乙说法');
    } finally {
      await h.finish();
    }
  });

  for (final alive in [false, true]) {
    testWidgets('等 restore 时清除了学习数据，旧材料不再发出去（运行${alive ? '还在' : '已过期'}）', (
      tester,
    ) async {
      final ask = _Ask()..restoreGate = Completer<bool>();
      final h = await _start(tester, ask);
      try {
        await tester.runAsync(() => _seed(h, 'race', title: '清除前的原问题'));
        await _open(h, 'race');
        await _type(h, tester, '再解释一下');
        expect(ask.restores, 1, reason: '发送停在等运行是否还在');
        await tester.runAsync(() => h.database.clearLearningData());
        ask.restoreGate!.complete(alive);
        await h.settle(30);
        expect(ask.starts, 0, reason: '清除之后不再开新的运行，也不带旧材料');
        expect(ask.sends, 0);
        expect(ask.startedContext, isNull);
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    });
  }

  testWidgets('学习数据已经清除后再发送，连运行是否还在也不去问', (tester) async {
    final ask = _Ask();
    final h = await _start(tester, ask);
    try {
      await tester.runAsync(() => _seed(h, 'cleared', title: '清除前的原问题'));
      await _open(h, 'cleared');
      await tester.runAsync(() => h.database.clearLearningData());
      await h.settle();
      await _type(h, tester, '再解释一下');
      expect(ask.calls, 0);
      expect(tester.takeException(), isNull);
    } finally {
      await h.finish();
    }
  });

  testWidgets('首轮就被打断的答疑从历史重试，仍走开场而不是往不存在的运行追加', (tester) async {
    final ask = _Ask();
    final h = await _start(tester, ask);
    try {
      await tester.runAsync(
        () => _seed(
          h,
          'first',
          title: '首轮问题',
          turns: [
            _student('first-q', '首轮问题'),
            const TutorTurn(
              id: 'first-a',
              role: TurnRole.tutor,
              interrupted: true,
            ),
          ],
        ),
      );
      await _open(h, 'first');
      expect(find.text('重试'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await h.settle(30);
      expect(ask.starts, 1);
      expect(ask.startedQuestion, '首轮问题');
      expect(ask.sends, 0);
      expect(ask.restores, 0);
    } finally {
      await h.finish();
    }
  });

  testWidgets('已经有过回答的会话，被打断的追问重试走追加输入', (tester) async {
    final ask = _Ask();
    final h = await _start(tester, ask);
    try {
      await tester.runAsync(
        () => _seed(
          h,
          'follow',
          title: '先问',
          turns: [
            _student('f-q1', '先问'),
            _answer('f-a1', '先答'),
            _student('f-q2', '追问'),
            const TutorTurn(
              id: 'f-a2',
              role: TurnRole.tutor,
              interrupted: true,
            ),
          ],
        ),
      );
      await _open(h, 'follow');
      await tester.tap(find.text('重试'));
      await h.settle(30);
      expect(ask.sends, 1);
      expect(ask.starts, 0);
    } finally {
      await h.finish();
    }
  });

  group('停止后紧接着发送', () {
    // 第一轮的回复一直没结束，停止请求也卡着；再发第二问。
    Future<void> firstQuestionPending(
      AppHarness h,
      WidgetTester tester,
      _Ask ask,
    ) async {
      await tester.runAsync(() => _seed(h, 'seq', closed: true));
      await _open(h, 'seq');
      await _type(h, tester, '第一问');
      expect(ask.starts, 1);
    }

    testWidgets('要等停止请求返回，再开始新一轮', (tester) async {
      final ask = _Ask()
        ..holdFirstStart = true
        ..cancelGate = Completer<void>();
      final h = await _start(tester, ask);
      try {
        await firstQuestionPending(h, tester, ask);
        await _type(h, tester, '第二问');
        expect(ask.cancelled, hasLength(1), reason: '先停掉第一轮的运行');
        expect(ask.starts, 1, reason: '停止请求还没返回，不开始新一轮');
        ask.cancelGate!.complete();
        await h.settle(30);
        expect(ask.starts, 2);
        expect(ask.startedQuestion, '第二问');
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    });

    testWidgets('停止请求一直不返回，最多等几秒，不卡住后面的提问', (tester) async {
      final ask = _Ask()
        ..holdFirstStart = true
        ..cancelGate = Completer<void>();
      final h = await _start(tester, ask);
      try {
        await firstQuestionPending(h, tester, ask);
        await _type(h, tester, '第二问');
        expect(ask.starts, 1);
        await tester.pump(const Duration(seconds: 4));
        await h.settle(30);
        expect(ask.starts, 2, reason: '等满时限后照常发出');
        expect(tester.takeException(), isNull);
      } finally {
        await h.finish();
      }
    });
  });
}
