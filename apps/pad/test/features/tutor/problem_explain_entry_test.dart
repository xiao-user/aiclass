import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/features/review/presentation/review_session_controller.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast.dart';

import '../../support/app_harness.dart';
import '../../support/fake_tutor.dart';

class _Tutor extends FakeTutor {
  int starts = 0;
  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) {
    starts++;
    return const Stream.empty();
  }
}

Future<void> _openBoard(
  AppHarness h,
  _Tutor tutor,
  Problem expected, {
  String label = '看板书讲解',
}) async {
  await h.tester.ensureVisible(find.text(label));
  await h.tester.tap(find.text(label));
  await h.settle(24);
  expect(tutor.explanationProblems, [expected]);
  expect(tutor.starts, 0, reason: '直接进入板书，不先开一对一');
  expect(h.location, startsWith('/home/explain/'));
}

Future<void> _showBoard(AppHarness h, _Tutor tutor) async {
  tutor.last.add(
    const TutorEvent.blockCompleted(
      turnId: 'board',
      block: TutorBlock.beat(
        id: 'b1',
        say: '按题目条件列式。',
        acts: [
          BoardAct(act: BoardActKind.write, line: 'l1', content: '根据已知条件列式。'),
        ],
      ),
    ),
  );
  tutor.last.add(
    const TutorEvent.turnCompleted(
      turnId: 'board',
      phase: TutorPhase.understand,
      awaiting: AwaitingInput(),
      hint: HintState(available: false),
    ),
  );
  await h.settle(12);
  expect(find.text('思路分析'), findsOneWidget);
}

Future<int> _localSessions(AppHarness h) async => (await h.tester.runAsync(
  () => AppDatabase.tutorSessions.find(h.database.db),
))!.length;

void main() {
  testWidgets('练习题可直接看板书：不创建一对一记录，不自动判对，返回保留当前题', (tester) async {
    final tutor = _Tutor();
    final h = AppHarness(tester);
    await h.start(
      overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
    );
    h.go(AppRoutes.practice);
    await h.settle(20);
    await tester.tap(find.byType(HubHeroBlock).first);
    await h.settle(30);
    final before = h.container.read(practiceFlowProvider) as FlowActive;
    final count = await _localSessions(h);
    await _openBoard(h, tutor, before.problem);
    expect((h.container.read(practiceFlowProvider) as FlowActive).hintLevel, 0);
    await _showBoard(h, tutor);
    final helped = h.container.read(practiceFlowProvider) as FlowActive;
    expect(helped.hintLevel, 4);
    expect(helped.session.answers, before.session.answers);
    expect(await _localSessions(h), count);
    h.container.read(appRouterProvider).pop();
    await h.settle(12);
    expect(h.location, AppRoutes.practiceSession);
    expect(
      (h.container.read(practiceFlowProvider) as FlowActive).problem,
      before.problem,
    );
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('打开板书失败不算看过帮助', (tester) async {
    final tutor = _Tutor();
    final h = AppHarness(tester);
    await h.start(
      overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
    );
    h.go(AppRoutes.practice);
    await h.settle(20);
    await tester.tap(find.byType(HubHeroBlock).first);
    await h.settle(30);
    final before = h.container.read(practiceFlowProvider) as FlowActive;
    await _openBoard(h, tutor, before.problem);
    tutor.last.add(const TutorEvent.error(code: 'offline', message: 'offline'));
    await h.settle(12);
    expect((h.container.read(practiceFlowProvider) as FlowActive).hintLevel, 0);
    await h.finish();
  });

  testWidgets('错题详情直接打开当前题，观看不创建一对一或修改错题状态', (tester) async {
    final tutor = _Tutor();
    final h = AppHarness(tester);
    await h.start(
      overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
    );
    final repository = h.container.read(mistakeRepositoryProvider);
    final entry = (await tester.runAsync(repository.getAll))!.first;
    final count = await _localSessions(h);
    h.go(AppRoutes.mistake(entry.id));
    await h.settle(20);
    await tester.tap(find.text('查看解析'));
    await h.settle(12);
    await _openBoard(h, tutor, entry.problem, label: '开始讲解');
    await _showBoard(h, tutor);
    expect(await _localSessions(h), count);
    expect(await tester.runAsync(() => repository.getById(entry.id)), entry);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('复习题在揭答案前可看板书，看过后不能再记为独立完成', (tester) async {
    final tutor = _Tutor();
    final h = AppHarness(tester);
    await h.start(
      overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
    );
    h.go(AppRoutes.reviewSession);
    await h.settle(30);
    final before = h.container.read(reviewSessionProvider).value!;
    expect(before.revealed, isFalse);
    final entry = before.current!;
    await _openBoard(h, tutor, entry.problem);
    await _showBoard(h, tutor);
    expect(
      h.container.read(reviewSessionProvider).value!.explanationShown,
      isTrue,
    );
    h.container.read(appRouterProvider).pop();
    await h.settle(12);
    final controller = h.container.read(reviewSessionProvider.notifier);
    controller.reveal();
    await h.settle(8);
    final independent = tester.widget<AppButton>(
      find.widgetWithText(AppButton, '做对了'),
    );
    expect(independent.onPressed, isNull);
    await tester.runAsync(() => controller.answer(ReviewOutcome.independent));
    final saved = await tester.runAsync(
      () => h.container.read(mistakeRepositoryProvider).getById(entry.id),
    );
    expect(saved!.review.history.last.outcome, ReviewOutcome.withHelp);
    expect(
      h.container.read(reviewSessionProvider).value!.explanationShown,
      isFalse,
    );
    expect(tester.takeException(), isNull);
    await h.finish();
  });
}
