import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/circle/circle_source.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/parent_settings.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:aiclass_pad/shared/ink/scratchpad_layer.dart';
import 'package:aiclass_pad/shared/widgets/problem_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 用模拟题库里的标准答案（或故意答错）作答当前这一题，然后点「检查」。
Future<void> answerCurrent(
  AppHarness h, {
  bool correct = true,
  bool check = true,
}) async {
  final flow = h.container.read(practiceFlowProvider) as FlowActive;
  final entry = [
    ...mockBank,
    ...mockGeneratedItems,
  ].firstWhere((e) => e.id == flow.planned.id);
  if (entry.type == ProblemType.choice) {
    final keys = ['a', 'b', 'c', 'd'];
    final pick = correct
        ? entry.answer
        : keys.firstWhere((k) => k != entry.answer);
    await h.tester.tap(find.text(pick.toUpperCase()));
  } else {
    await h.tester.enterText(
      find.byType(EditableText).first,
      correct ? entry.answer : '99999',
    );
  }
  await h.settle(4);
  if (check) {
    await h.tester.tap(find.text('检查'));
    await h.settle(10);
  }
}

/// 当前这一题所在知识点的模拟提示（L1、L2）。
List<String> hintsOfCurrent(AppHarness h) {
  final flow = h.container.read(practiceFlowProvider) as FlowActive;
  return mockHints[[
    ...mockBank,
    ...mockGeneratedItems,
  ].firstWhere((e) => e.id == flow.planned.id).kp]!;
}

/// 提示取不到（断网）的模拟题库：其余都和模拟服务一样。
class _OfflineHints implements PracticeRepository {
  _OfflineHints(this.inner);

  final MockPracticeRepository inner;

  @override
  Future<PracticeHint> hint(String problemId, int level) =>
      Future.error(const NetworkException('offline'));

  @override
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query) =>
      inner.recommend(query);

  @override
  Future<List<KpBankStat>> kpStats() => inner.kpStats();

  @override
  Future<ProblemPage> listProblems({
    required String kp,
    ProblemType? type,
    int? difficulty,
    int offset = 0,
    int limit = 30,
  }) => inner.listProblems(
    kp: kp,
    type: type,
    difficulty: difficulty,
    offset: offset,
    limit: limit,
  );

  @override
  Future<List<Problem>> problems(List<String> ids) => inner.problems(ids);

  @override
  Future<CheckResult> check(
    String problemId,
    PlayerAnswer answer, {
    double? predicted,
    CheckContext? context,
  }) => inner.check(problemId, answer, predicted: predicted, context: context);

  @override
  Future<AdaptiveStep> nextProblem(AdaptiveQuery query) =>
      inner.nextProblem(query);

  @override
  Future<GenerateStatus> generate(GenerateQuery query) => inner.generate(query);

  @override
  Future<void> report(String problemId, ProblemReportReason reason) =>
      inner.report(problemId, reason);
}

/// 推荐里只有一道题池里 AI 出的题（填空，答案 20）的模拟网关；记下收到的举报。
class _AiItemRepository extends MockPracticeRepository {
  _AiItemRepository() : super(latency: Duration.zero);

  final reports = <(String, ProblemReportReason)>[];

  @override
  Future<List<PracticeSetPlan>> recommend(RecommendQuery query) async => [
    const PracticeSetPlan(
      id: 'set-ai',
      kind: PracticeSetKind.mixed,
      focusKp: 'm8a-triangle',
      predictedSuccess: 0.7,
      problems: [
        PlannedProblem(
          id: 'ai-mock00000001',
          kpIds: ['m8a-triangle'],
          focusKp: 'm8a-triangle',
          difficulty: 1,
          type: ProblemType.fill,
          role: PlanRole.focus,
          predicted: 0.7,
          origin: ProblemOrigin.ai,
        ),
      ],
    ),
  ];

  @override
  Future<void> report(String problemId, ProblemReportReason reason) async =>
      reports.add((problemId, reason));
}

class _CompletedTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) async* {
    yield const TutorEvent.turnStarted(turnId: 'completed');
    yield const TutorEvent.turnCompleted(
      turnId: 'completed',
      phase: TutorPhase.completed,
      awaiting: AwaitingInput(),
      hint: HintState(),
      outcome: SessionOutcome(
        solved: false,
        hintsUsed: 0,
        maxHintLevel: 0,
        wrongAttempts: 0,
        evidenceEligible: false,
      ),
    );
  }

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) => const Stream.empty();
  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}
  @override
  Future<void> cancel(String sessionId) async {}
  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}
}

Future<AppHarness> startSession(
  WidgetTester tester, {
  Size size = const Size(1180, 820),
  List<Override> overrides = const [],
}) async {
  final h = AppHarness(tester);
  await h.start(size: size, overrides: overrides);
  h.go(AppRoutes.practice);
  await h.settle(20);
  await tester.tap(find.byType(HubHeroBlock).first);
  await h.settle(30);
  return h;
}

/// 点「我不会」，再点面板里的这一行。
Future<void> tapHelp(AppHarness h, String row) async {
  await h.tester.tap(find.text('我不会'));
  await h.settle(10);
  await h.tester.tap(find.text(row));
  await h.settle(20);
}

void main() {
  group('练习首页', () {
    testWidgets('新学生：只有一张摸底小测，点开始进入做题', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);

      expect(find.text('摸底小测'), findsWidgets);
      expect(find.text('摸底小测'), findsOneWidget);
      expect(find.byType(HubHeroBlock), findsOneWidget);
      // 新学生没有挑战组
      expect(find.text('挑战一下'), findsNothing);

      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);
      expect(find.text('检查'), findsOneWidget);
      expect(find.textContaining('第 1 /'), findsWidgets);
      await h.finish();
    });

    testWidgets('有了学情：为你精选 + 挑战；点「按章节」列出本年级的章', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      await h.practiced({
        'm7a-rational': List.filled(6, PracticeOutcome.independent),
        'm7a-rational-ops': List.filled(6, PracticeOutcome.independent),
        'm8b-pythagorean': [PracticeOutcome.wrong, PracticeOutcome.wrong],
      }, difficulty: 3);
      h.go(AppRoutes.practice);
      await h.settle(24);

      expect(find.text('为你精选'), findsWidgets);
      // 最薄弱的是勾股定理（答错两次）
      expect(find.text('勾股定理'), findsWidgets);
      expect(find.textContaining('挑战一下'), findsWidgets);
      expect(find.text('换一组'), findsOneWidget);

      await tester.tap(find.text('按章节'));
      await h.settle(20);
      // 每一章是一个块，块上写着"年级学期 · 章号"
      expect(find.textContaining('八年级上册'), findsWidgets);
      expect(find.text('三角形'), findsOneWidget);
      // 默认是学生自己的年级
      expect(find.textContaining('七年级上册'), findsNothing);
      await tester.tap(find.text('七年级').first);
      await h.settle(20);
      expect(find.textContaining('七年级上册'), findsWidgets);
      expect(find.text('有理数'), findsOneWidget);
      await h.finish();
    });

    testWidgets('按章节：年级胶囊在顶带里；七年级 12 章一屏装得下、不滚动，环和章号都放得下', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade7);
      h.go('${AppRoutes.practice}?tab=chapters');
      await h.settle(24);

      expect(find.byType(HubBlock), findsNWidgets(12));
      expect(
        find.descendant(
          of: find.byType(HubGrid),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
        reason: '块间隙加大之后，12 章也要装得下',
      );
      expect(
        tester.getRect(find.text('七年级')).bottom,
        lessThan(AppSizes.hubTopBarHeight),
        reason: '年级胶囊在顶带里，不占舞台的竖向空间',
      );
      expect(find.textContaining('七年级上册'), findsWidgets);
      expect(find.byType(HubMasteryRing), findsWidgets);
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('按章节：1176 × 706（华为平板，密度归一后）七年级 12 章也不滚动，不溢出', (tester) async {
      final h = AppHarness(tester);
      await h.start(size: const Size(1176, 706), grade: Grade.grade7);
      h.go('${AppRoutes.practice}?tab=chapters');
      await h.settle(24);
      expect(find.byType(HubBlock), findsNWidgets(12));
      expect(
        find.descendant(
          of: find.byType(HubGrid),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      // 块矮一些：放不下的小字先去掉，环和章名还在
      expect(find.byType(HubMasteryRing), findsWidgets);
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('按章节：第一块的状态胶囊写全（"有把握"不被截成"有…"）', (tester) async {
      final h = AppHarness(tester);
      await h.start(grade: Grade.grade7);
      await h.practiced({
        'm7a-rational': List.filled(6, PracticeOutcome.independent),
      }, difficulty: 3);
      h.go('${AppRoutes.practice}?tab=chapters');
      await h.settle(24);
      expect(find.text('有把握'), findsOneWidget);
      await h.finish();
    });

    testWidgets('按章节：选了别的年级，切到别的页签再回来还停在那个年级', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go('${AppRoutes.practice}?tab=chapters');
      await h.settle(24);
      await tester.tap(find.text('九年级'));
      await h.settle(20);
      expect(find.textContaining('九年级上册'), findsWidgets);

      await tester.tap(find.text('为你推荐'));
      await h.settle(20);
      expect(find.text('九年级'), findsNothing, reason: '胶囊只在「按章节」里');
      await tester.tap(find.text('按章节'));
      await h.settle(20);
      expect(find.textContaining('九年级上册'), findsWidgets);
      expect(find.textContaining('八年级上册'), findsNothing);
      await h.finish();
    });

    testWidgets('按章节（窄窗）：年级胶囊在舞台上面单独一行，也能切年级', (tester) async {
      final h = AppHarness(tester);
      await h.start(size: const Size(420, 860), grade: Grade.grade7);
      h.go('${AppRoutes.practice}?tab=chapters');
      await h.settle(24);
      expect(
        tester.getRect(find.text('七年级')).top,
        greaterThan(AppSizes.hubTopBarHeight),
        reason: '窄窗顶带放不下，胶囊在舞台上面',
      );
      await tester.tap(find.text('八年级'));
      await h.settle(20);
      expect(find.textContaining('八年级上册'), findsWidgets);
      await h.finish();
    });

    testWidgets('学情变了之后，推荐跟着变，不会一直停在摸底上', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      expect(find.text('摸底小测'), findsOneWidget);

      // 比如在别处讲完了一道题：学情有了
      await h.practiced({
        'm7a-rational': List.filled(3, PracticeOutcome.independent),
      });
      await h.settle(40);
      expect(find.text('摸底小测'), findsNothing);
      expect(find.text('为你精选'), findsWidgets);
      await h.finish();
    });

    testWidgets('错题复习：嵌在练习页里', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.textContaining('错题复习').first);
      await h.settle(20);
      expect(find.widgetWithText(HubBlock, '错题复习'), findsOneWidget);
      expect(find.textContaining('未来 7 天'), findsOneWidget);
      await h.finish();
    });

    testWidgets('老的复习地址跳到练习页的「错题复习」', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.review);
      await h.settle(20);
      expect(find.textContaining('未来 7 天'), findsOneWidget);
      await h.finish();
    });
  });

  group('一组练习', () {
    for (final size in [const Size(1180, 820), const Size(390, 844)]) {
      testWidgets('填空作答 $size：特大字号可输入符号、滚动检查并访问反馈操作', (tester) async {
        final h = await startSession(tester, size: size);
        await tester.runAsync(
          () => h.container
              .read(preferencesProvider.notifier)
              .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
        );
        final current = h.container.read(practiceFlowProvider) as FlowActive;
        final entry = mockBank.firstWhere((e) => e.type == ProblemType.fill);
        final plan = current.session.plan.copyWith(
          id: 'compact-fill-layout',
          problems: [
            PlannedProblem(
              id: entry.id,
              kpIds: [entry.kp],
              focusKp: entry.kp,
              difficulty: entry.difficulty,
              type: entry.type,
              role: PlanRole.focus,
              predicted: 0.7,
            ),
          ],
        );
        await tester.runAsync(
          () => h.container.read(practiceFlowProvider.notifier).start(plan),
        );
        await h.settle(20);
        final field = find.byType(AppTextField);
        await tester.ensureVisible(field);
        expect(
          tester.getSize(field).width,
          lessThanOrEqualTo(AppSizes.practiceAnswerWidth),
        );
        await tester.enterText(find.byType(EditableText), '1');
        await tester.ensureVisible(find.text('π'));
        await tester.tap(find.text('π'));
        await h.settle(4);
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          '1π',
        );
        await tester.enterText(find.byType(EditableText), entry.answer);
        await h.settle(4);
        await tester.ensureVisible(find.text('检查'));
        await tester.tap(find.text('检查'));
        await h.settle(20);
        expect(find.text('答对了'), findsOneWidget);
        expect(find.byType(AppBottomPanel), findsNothing);
        await tester.ensureVisible(find.text('看小结'));
        await tester.tap(find.text('看小结'));
        await h.settle(20);
        expect(tester.takeException(), isNull);
        await h.finish();
      });
    }

    for (final circleHelp in [false, true]) {
      testWidgets('从错答进入AI带练保留作答与帮助上下文：圈选帮助=$circleHelp', (tester) async {
        final h = await startSession(tester);
        if (circleHelp) {
          final s = h.container.read(practiceFlowProvider) as FlowActive;
          h.container
              .read(practiceFlowProvider.notifier)
              .recordCircleHelp(sessionId: s.session.id, index: s.index);
        }
        await answerCurrent(h, correct: false);
        final before = h.container.read(practiceFlowProvider) as FlowActive;
        final draft = before.draft!;
        await tester.tap(find.text('AI 带我做这题'));
        await h.settle(30);
        final recent = await tester.runAsync(
          () => h.container
              .read(tutorSessionRepositoryProvider)
              .startedSince(DateTime(2000)),
        );
        final session = recent!.singleWhere(
          (s) => s.context?.initialAttempt != null,
        );
        expect(session.problem.id, before.problem.id);
        expect(session.context!.teachingPolicyVersion, 1);
        expect(session.fromPractice, isTrue);
        expect(session.context!.initialAttempt!.kind, draft.kind.name);
        expect(session.context!.initialAttempt!.value, draft.value);
        expect(session.context!.initialAttempt!.reportedCorrect, false);
        expect(session.context!.initialAttempt!.hintsUsed, circleHelp ? 1 : 0);
        expect(session.context!.practiceHintsUsed, circleHelp ? 1 : 0);
        expect(h.location, AppRoutes.tutor(session.id));
        await h.finish();
      });
    }

    testWidgets('带练完成后继续同一组练习，不显示回到首页或再拍一道', (tester) async {
      final h = await startSession(
        tester,
        overrides: [
          tutorRepositoryProvider.overrideWithValue(_CompletedTutor()),
        ],
      );
      await answerCurrent(h, correct: false);
      final before = h.container.read(practiceFlowProvider) as FlowActive;
      await tester.tap(find.text('AI 带我做这题'));
      await h.settle(30);
      expect(find.text('继续练习'), findsOneWidget);
      expect(find.text('回到首页'), findsNothing);
      expect(find.text('再拍一道'), findsNothing);
      await tester.tap(find.text('继续练习'));
      await h.settle(25);
      expect(h.location, AppRoutes.practiceSession);
      final after = h.container.read(practiceFlowProvider) as FlowActive;
      expect(after.session.id, before.session.id);
      expect(after.index, before.index);
      expect(after.planned.id, before.planned.id);
      expect(after.phase, QuestionPhase.feedback);
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('从头做到尾：答题、反馈、小结，掌握度和错题本都更新了', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);

      final total =
          (h.container.read(practiceFlowProvider) as FlowActive).total;
      expect(total, greaterThanOrEqualTo(3));

      // 第 1 题答对：反馈条出现，选项锁住
      await answerCurrent(h);
      expect(find.text('答对了'), findsOneWidget);
      expect(find.text('继续'), findsOneWidget);
      expect(find.text('检查'), findsNothing);

      await tester.tap(find.text('继续'));
      await h.settle(20);
      // 第 2 题故意答错：还差一点 + 正确答案 + 加入错题本
      await answerCurrent(h, correct: false);
      expect(find.text('还差一点'), findsOneWidget);
      expect(find.textContaining('正确答案'), findsOneWidget);
      expect(find.text('已加入错题本，明天开始复习'), findsOneWidget);
      expect(find.text('AI 带我做这题'), findsOneWidget);

      var index = 2;
      while (index < total) {
        await tester.tap(find.text('继续'));
        await h.settle(20);
        await answerCurrent(h);
        index++;
      }
      await tester.tap(find.text('看小结'));
      await h.settle(40);

      expect(find.text('掌握度变化'), findsOneWidget);
      expect(
        find.textContaining('做对了 ${total - 1} / $total 题'),
        findsOneWidget,
      );
      expect(find.text('再来一组'), findsOneWidget);
      expect(find.text('看图谱'), findsOneWidget);
      expect(find.textContaining('1 题已加入错题本'), findsOneWidget);

      final mistakes = await tester.runAsync(
        () => h.container.read(mistakeRepositoryProvider).getAll(),
      );
      expect(
        mistakes!.where((m) => m.source == MistakeSource.practice),
        hasLength(1),
      );
      final snapshot = await tester.runAsync(
        () async =>
            (await h.container.read(learningServiceProvider.future)).snapshot(),
      );
      expect(snapshot!.isEmpty, isFalse);

      await tester.tap(find.text('完成'));
      await h.settle(30);
      // 回到练习首页：已经有学情，不再是摸底
      expect(find.text('为你精选'), findsWidgets);
      expect(find.text('摸底小测'), findsNothing);
      await h.finish();
    });

    testWidgets('作答时有回应：答对 correct、答错 wrong、做完 complete；读题时是安静的', (
      tester,
    ) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();

      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);
      // 进入一组：一声"唰"；读题、选答案之前没有别的声音
      expect(h.feedback.player.sounds, contains(AppSound.whoosh));
      expect(h.feedback.player.sounds, isNot(contains(AppSound.correct)));
      final total =
          (h.container.read(practiceFlowProvider) as FlowActive).total;

      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();
      await answerCurrent(h);
      h.feedback.advance(const Duration(seconds: 1));
      expect(h.feedback.player.sounds, contains(AppSound.correct));
      expect(h.feedback.haptics.performed, contains(AppHaptic.medium));

      await tester.tap(find.text('继续'));
      await h.settle(20);
      h.feedback.player.played.clear();
      h.feedback.haptics.performed.clear();
      h.feedback.advance(const Duration(seconds: 1));
      await answerCurrent(h, correct: false);
      expect(h.feedback.player.sounds, contains(AppSound.wrong));
      expect(h.feedback.player.sounds, isNot(contains(AppSound.correct)));
      expect(h.feedback.haptics.performed, contains(AppHaptic.lightTwice));

      for (var i = 2; i < total; i++) {
        await tester.tap(find.text('继续'));
        await h.settle(20);
        h.feedback.advance(const Duration(seconds: 1));
        await answerCurrent(h);
      }
      h.feedback.player.played.clear();
      h.feedback.advance(const Duration(seconds: 1));
      await tester.tap(find.text('看小结'));
      await h.settle(30);
      // 一组做完：complete（没有知识点真正掌握，所以不是 mastery）
      expect(h.feedback.player.sounds, contains(AppSound.complete));
      expect(h.feedback.player.sounds, isNot(contains(AppSound.mastery)));
      await h.finish();
    });

    testWidgets('一题没做就点 ×：直接退出；做了题再点 ×：要确认，之后可以接着做', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);

      // 一题没做：直接回到首页
      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(20);
      expect(find.text('检查'), findsNothing);
      expect(find.text('继续上次的练习'), findsNothing);

      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);
      await answerCurrent(h);
      await tester.tap(find.text('继续'));
      await h.settle(20);

      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(10);
      expect(find.text('现在退出吗？'), findsOneWidget);
      // 先选"继续做题"
      await tester.tap(find.text('继续做题'));
      await h.settle(10);
      expect(find.text('检查'), findsOneWidget);

      await tester.tap(find.byIcon(AppIcons.close));
      await h.settle(10);
      await tester.tap(find.text('退出'));
      await h.settle(30);
      expect(find.text('继续上次的练习'), findsOneWidget);

      await tester.tap(find.text('继续上次的练习'));
      await h.settle(30);
      expect(find.textContaining('第 2 /'), findsWidgets);
      await h.finish();
    });

    testWidgets('选择题：不选就不能检查；选了才亮', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);

      final flow = h.container.read(practiceFlowProvider) as FlowActive;
      expect(flow.canSubmit, isFalse);
      await tester.tap(find.text('检查'), warnIfMissed: false);
      await h.settle(10);
      expect(
        (h.container.read(practiceFlowProvider) as FlowActive).phase,
        QuestionPhase.answering,
      );
      await answerCurrent(h, check: false);
      expect(
        (h.container.read(practiceFlowProvider) as FlowActive).canSubmit,
        isTrue,
      );
      await h.finish();
    });
  });

  group('草稿纸（悬浮按钮 + 弹层）', () {
    // 工作区统一四边 16：内容、悬浮按钮和展开的草稿纸沿用同一边距。
    const wideMargin = EdgeInsets.all(AppSpacing.l);
    const portraitMargin = EdgeInsets.all(AppSpacing.l);

    Rect layerRect(WidgetTester tester) =>
        tester.getRect(find.byType(ScratchpadLayer));
    Rect panelRect(WidgetTester tester) =>
        tester.getRect(find.byType(AppFloatingPanel));
    Future<void> toggle(AppHarness h) async {
      await h.tester.tap(find.byType(AppFab));
      await h.settle(10);
    }

    testWidgets('横屏：检查固定在右栏底部，答案独立滚动，草稿按钮固定左下角', (tester) async {
      final h = await startSession(tester);
      final layer = layerRect(tester);
      final fab = tester.getRect(find.byType(AppFab));
      expect(find.text('草稿纸'), findsOneWidget);
      expect(fab.left, layer.left + wideMargin.left);
      expect(fab.bottom, layer.bottom - wideMargin.bottom);
      expect(find.byType(AppBottomPanel), findsNothing);
      expect(find.byType(InkSurface), findsNothing);
      final check = tester.getRect(find.widgetWithText(AppButton, '检查'));
      final help = tester.getRect(find.widgetWithText(AppButton, '我不会'));
      final answer = tester.getRect(find.byType(AppOptionTile).last);
      expect(check.top, greaterThanOrEqualTo(answer.bottom));
      final footer = tester.getRect(
        find.byKey(const ValueKey('practice-check-panel')),
      );
      expect(footer.bottom, layer.bottom - wideMargin.bottom);
      expect(check.right, lessThanOrEqualTo(footer.right));
      expect(
        footer.left,
        greaterThan(tester.getRect(find.byType(ProblemView)).right),
      );
      expect(check.center.dy, help.center.dy);
      expect(check.width, lessThan(AppSizes.practiceCheckWidth));
      expect(
        check.height,
        lessThanOrEqualTo(AppSizes.buttonMedium + AppSizes.pressDepth),
      );
      expect(layer.contains(check.center), isTrue);
      // 顶部仍然保留关闭的48dp触控区，只收紧空白。
      final close = tester.getRect(find.byType(AppIconButton).first);
      expect(close.height, AppSizes.minTouchTarget);
      expect(layer.top - close.bottom, AppSpacing.s);
      await h.finish();
    });

    testWidgets('窄窗检查模块与草稿按钮互不遮挡', (tester) async {
      final h = await startSession(tester, size: const Size(390, 844));
      final footer = tester.getRect(
        find.byKey(const ValueKey('practice-check-panel')),
      );
      final fab = tester.getRect(find.byType(AppFab));
      expect(fab.bottom, lessThanOrEqualTo(footer.top));
      await tester.tap(find.text('我不会'));
      await h.settle(10);
      expect(find.text('给我一个提示'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('横屏高度不足时答案可滚动，检查区位置不随滚动移动', (tester) async {
      final h = await startSession(tester, size: const Size(1180, 520));
      final check = find.byKey(const ValueKey('practice-check-panel'));
      final before = tester.getRect(check);
      final flow = h.container.read(practiceFlowProvider) as FlowActive;
      final answerScroll = find.byKey(
        ValueKey('practice-answer-${flow.index}-${flow.problem.id}'),
      );
      await tester.drag(answerScroll, const Offset(0, -500));
      await h.settle(10);
      expect(tester.getRect(check), before);
      final lastOption = find.byType(AppOptionTile).last;
      expect(tester.getRect(lastOption).bottom, lessThan(before.top));
      await tester.tap(lastOption);
      await h.settle(4);
      expect(
        (h.container.read(practiceFlowProvider) as FlowActive).canSubmit,
        isTrue,
      );
      await tester.tap(find.text('检查'));
      await h.settle(20);
      expect(find.byType(AppFeedbackBar), findsOneWidget);
      expect(
        tester.widget<AppFeedbackBar>(find.byType(AppFeedbackBar)).inline,
        isFalse,
      );
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('横屏：点开的弹层四边留的就是作答区的页边距，盖住题目和作答；点「收起」回去', (tester) async {
      final h = await startSession(tester);
      final layer = layerRect(tester);
      final problem = tester.getCenter(find.byType(ProblemView));
      await toggle(h);

      expect(panelRect(tester), wideMargin.deflateRect(layer));
      expect(panelRect(tester).contains(problem), isTrue);
      expect(find.byType(InkSurface), findsOneWidget);

      await tester.tap(find.text('收起'));
      await h.settle(10);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.byType(AppFab), findsOneWidget);
      await h.finish();
    });

    testWidgets('竖屏（中等窗口）：同样是左下角的悬浮按钮，作答区下面不再有「草稿纸」文字按钮', (tester) async {
      final h = await startSession(tester, size: const Size(700, 1000));
      final layer = layerRect(tester);
      final fab = tester.getRect(find.byType(AppFab));
      expect(find.text('草稿纸'), findsOneWidget, reason: '只有悬浮按钮上的这一个');
      expect(fab.left, layer.left + portraitMargin.left);
      expect(fab.bottom, layer.bottom - portraitMargin.bottom);

      await toggle(h);
      expect(panelRect(tester), portraitMargin.deflateRect(layer));
      await h.finish();
    });

    testWidgets('草稿收起后可检查，判分反馈从底部推出并独立于答案滚动', (tester) async {
      final h = await startSession(tester);
      await answerCurrent(h, check: false);
      await toggle(h);
      expect(find.byType(AppFloatingPanel), findsOneWidget);

      await tester.tap(find.text('收起'));
      await h.settle(10);
      await tester.tap(find.text('检查'));
      await h.settle(20);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(find.text('答对了'), findsOneWidget);
      expect(
        tester.widget<AppFeedbackBar>(find.byType(AppFeedbackBar)).inline,
        isFalse,
      );
      final feedback = tester.getRect(find.byType(AppFeedbackBar));
      final study = tester.getRect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CircleSource &&
              widget.content.id.startsWith('practice:'),
        ),
      );
      expect(feedback.bottom, closeTo(study.bottom, 1));
      expect(find.byKey(const ValueKey('practice-check-panel')), findsNothing);
      expect(find.byType(AppBottomPanel), findsNothing);
      await h.finish();
    });

    testWidgets('判分后可回看草稿，收起并继续后草稿清空', (tester) async {
      final h = await startSession(tester);
      await toggle(h);
      final pad = tester
          .widget<ScratchpadLayer>(find.byType(ScratchpadLayer))
          .controller!;
      pad.commitStroke('s1', const [InkPoint(1, 1, 0.5), InkPoint(9, 9, 0.5)]);
      await tester.tap(find.text('收起'));
      await h.settle(10);

      await answerCurrent(h);
      // 看反馈时再翻开草稿纸：笔迹还在
      await toggle(h);
      expect(find.byType(AppFloatingPanel), findsOneWidget);
      expect(pad.strokes, isNotEmpty);

      await tester.tap(find.text('收起'));
      await h.settle(10);
      await tester.tap(find.text('继续'));
      await h.settle(20);
      expect(find.byType(AppFloatingPanel), findsNothing);
      expect(pad.strokes, isEmpty);
      await h.finish();
    });

    testWidgets('旋转（窗口从横屏变竖屏）：开着的草稿纸还开着', (tester) async {
      final h = await startSession(tester);
      await toggle(h);
      expect(find.byType(AppFloatingPanel), findsOneWidget);

      tester.view.physicalSize = const Size(700, 1000);
      await h.settle(6);
      expect(find.byType(AppFloatingPanel), findsOneWidget);
      expect(panelRect(tester), portraitMargin.deflateRect(layerRect(tester)));
      await h.finish();
    });
  });

  group('给我一个提示', () {
    testWidgets('「我不会」里有三条路；点「给我一个提示」：题目下面出来 L1，有"叮"的一声', (tester) async {
      final h = await startSession(tester);
      h.feedback.player.played.clear();

      await tester.tap(find.text('我不会'));
      await h.settle(10);
      expect(find.text('给我一个提示'), findsOneWidget);
      expect(find.text('只指方向，不告诉你答案'), findsOneWidget);
      expect(find.text('AI 带我做这题'), findsOneWidget);
      expect(find.text('跳过这题'), findsOneWidget);

      await tester.tap(find.text('给我一个提示'));
      await h.settle(20);
      final hints = hintsOfCurrent(h);
      expect(find.text('提示 L1'), findsOneWidget);
      expect(find.textContaining(hints[0]), findsOneWidget);
      expect(find.text('AI 生成'), findsOneWidget);
      expect(find.text('再给一点提示'), findsOneWidget);
      expect(h.feedback.player.sounds, contains(AppSound.hint));
      // 还在这一题上，没进讲题
      expect(find.text('检查'), findsOneWidget);
      await h.finish();
    });

    testWidgets('点「再给一点提示」：出来 L2，之后没有更多了', (tester) async {
      final h = await startSession(tester);
      await tapHelp(h, '给我一个提示');
      await tester.tap(find.text('再给一点提示'));
      await h.settle(20);

      final hints = hintsOfCurrent(h);
      expect(find.text('提示 L1'), findsOneWidget);
      expect(find.text('提示 L2'), findsOneWidget);
      expect(find.textContaining(hints[1]), findsOneWidget);
      expect(find.text('再给一点提示'), findsNothing);

      // 「我不会」里也不再有提示这一条
      await tester.tap(find.text('我不会'));
      await h.settle(10);
      expect(find.text('给我一个提示'), findsNothing);
      expect(find.text('再给一点提示'), findsNothing);
      expect(find.text('AI 带我做这题'), findsOneWidget);
      await h.finish();
    });

    testWidgets('从「我不会」里要第二级：这一行写"再给一点提示"', (tester) async {
      final h = await startSession(tester);
      await tapHelp(h, '给我一个提示');
      await tester.tap(find.text('我不会'));
      await h.settle(10);
      expect(find.text('再给一点提示'), findsNWidgets(2), reason: '面板里一行，题目下面一个按钮');
      expect(find.text('点出关键的一步'), findsOneWidget);
      await tester.tap(find.text('点出关键的一步'));
      await h.settle(20);
      expect(find.text('提示 L2'), findsOneWidget);
      await h.finish();
    });

    testWidgets('家长设成"严格"：只给 L1，没有「再给一点提示」', (tester) async {
      final h = await startSession(
        tester,
        overrides: [
          initialParentSettingsProvider.overrideWithValue(
            const ParentSettings(hintStrictness: HintStrictness.strict),
          ),
        ],
      );
      await tapHelp(h, '给我一个提示');
      expect(find.text('提示 L1'), findsOneWidget);
      expect(find.text('再给一点提示'), findsNothing);
      await tester.tap(find.text('我不会'));
      await h.settle(10);
      expect(find.text('给我一个提示'), findsNothing);
      await h.finish();
    });

    testWidgets('用了提示做对：反馈条说"用提示做出来的"，进度条这一格是明黄色（带帮助）', (tester) async {
      final h = await startSession(tester);
      await tapHelp(h, '给我一个提示');
      await answerCurrent(h);

      expect(find.text('答对了'), findsOneWidget);
      expect(find.text('用提示做出来的，下次试试不用提示'), findsOneWidget);
      expect(find.text('你自己想出来的，一个提示都没用'), findsNothing);
      final segments = tester
          .widget<SegmentedProgress>(find.byType(SegmentedProgress))
          .segments;
      expect(segments.first, SegmentState.helped);
      // 提示卡片答完之后还在题目下面
      expect(find.text('提示 L1'), findsOneWidget);
      expect(find.text('再给一点提示'), findsNothing, reason: '判分之后不能再要');
      await h.finish();
    });

    testWidgets('没用提示做对：还是"一个提示都没用"，这一格是绿色', (tester) async {
      final h = await startSession(tester);
      await answerCurrent(h);
      expect(find.text('你自己想出来的，一个提示都没用'), findsOneWidget);
      final segments = tester
          .widget<SegmentedProgress>(find.byType(SegmentedProgress))
          .segments;
      expect(segments.first, SegmentState.success);
      await h.finish();
    });

    testWidgets('换到下一题：提示清空', (tester) async {
      final h = await startSession(tester);
      await tapHelp(h, '给我一个提示');
      await answerCurrent(h);
      await tester.tap(find.text('继续'));
      await h.settle(20);
      expect(find.text('提示 L1'), findsNothing);
      expect(find.text('检查'), findsOneWidget);
      await h.finish();
    });

    testWidgets('提示取不到（断网）：提示"没连上"，没有提示卡片，可以再试', (tester) async {
      final h = AppHarness(tester);
      await h.start(
        overrides: [
          practiceRepositoryProvider.overrideWithValue(
            _OfflineHints(MockPracticeRepository(latency: Duration.zero)),
          ),
        ],
      );
      h.go(AppRoutes.practice);
      await h.settle(20);
      await tester.tap(find.byType(HubHeroBlock).first);
      await h.settle(30);

      await tapHelp(h, '给我一个提示');
      expect(find.text('没连上，提示取不到，再试一次'), findsOneWidget);
      expect(find.text('提示 L1'), findsNothing);
      expect(find.text('正在想提示…'), findsNothing);
      // 这一级没算用过：「我不会」里还是"给我一个提示"
      await tester.tap(find.text('我不会'));
      await h.settle(10);
      expect(find.text('给我一个提示'), findsOneWidget);
      await h.finish();
    });

    testWidgets('竖屏：提示在题目和作答区之间', (tester) async {
      final h = await startSession(tester, size: const Size(834, 1194));
      await tapHelp(h, '给我一个提示');
      final hint = tester.getRect(find.text('提示 L1'));
      final check = tester.getRect(find.text('检查'));
      expect(hint.top, lessThan(check.top));
      expect(find.text('提示 L1'), findsOneWidget);
      await h.finish();
    });
  });

  group('tutor preparation', () {
    testWidgets(
      'only help intent and wrong feedback prepare the current problem once per stage',
      (tester) async {
        final prepared = <String>[];
        final h = await startSession(
          tester,
          overrides: [
            prepareTutorProvider.overrideWithValue(
              (problem, [grade]) => prepared.add(problem.id),
            ),
          ],
        );
        final current = h.container.read(practiceFlowProvider) as FlowActive;
        expect(prepared, isEmpty);
        await answerCurrent(h, correct: false, check: false);
        expect(prepared, isEmpty);
        await tapHelp(h, '给我一个提示');
        expect(prepared, [current.problem.id]);
        await tester.tap(find.text('我不会'));
        await h.settle(10);
        await tester.tap(find.text('再给一点提示').last);
        await h.settle(20);
        expect(prepared, [current.problem.id]);
        await tester.tap(find.text('检查'));
        await h.settle(20);
        expect(prepared, [
          current.problem.id,
          current.problem.id,
        ], reason: 'refresh after learning evidence is committed');
        await tester.tap(find.text('继续'));
        await h.settle(20);
        expect(
          prepared.length,
          2,
          reason: 'do not prepare the next problem without intent',
        );
        await h.finish();
      },
    );

    testWidgets('correct feedback does not start unused preparation', (
      tester,
    ) async {
      final prepared = <String>[];
      final h = await startSession(
        tester,
        overrides: [
          prepareTutorProvider.overrideWithValue(
            (problem, [grade]) => prepared.add(problem.id),
          ),
        ],
      );
      await answerCurrent(h);
      expect(prepared, isEmpty);
      await h.finish();
    });
  });

  group('知识点页', () {
    testWidgets('显示这一章的题目，「练这一章」开始一组', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practiceKp('m7a-linear-eq'));
      await h.settle(30);

      expect(find.text('一元一次方程'), findsWidgets);
      expect(find.text('练这一章'), findsOneWidget);
      expect(find.text('先要学会'), findsOneWidget);
      expect(find.text('这一章的全部题目'), findsOneWidget);
      expect(find.textContaining('第 1 题'), findsOneWidget);

      await tester.tap(find.text('选择题').first);
      await h.settle(20);
      expect(find.textContaining('第 1 题'), findsOneWidget);

      await tester.tap(find.text('练这一章'));
      await h.settle(30);
      expect(find.text('检查'), findsOneWidget);
      await h.finish();
    });

    testWidgets('点其中一道题：只做这一道', (tester) async {
      final h = AppHarness(tester);
      await h.start();
      h.go(AppRoutes.practiceKp('m7a-linear-eq'));
      await h.settle(30);
      await tester.tap(find.textContaining('第 2 题'));
      await h.settle(30);
      expect(find.textContaining('第 1 / 1 题'), findsWidgets);
      expect(find.text('检查'), findsOneWidget);
      await h.finish();
    });
  });

  // AI 补的题（practice.md「题不够时由 AI 出题补位」）
  group('AI 补的题', () {
    testWidgets('题池里的题带「AI 生成」；判分后可以报「这道题有问题」，报过就是「已反馈」', (tester) async {
      final repository = _AiItemRepository();
      final h = await startSession(
        tester,
        overrides: [practiceRepositoryProvider.overrideWithValue(repository)],
      );
      expect(find.text('AI 生成'), findsOneWidget);
      expect(find.text('这道题有问题'), findsNothing); // 判分之前没有

      await answerCurrent(h);
      expect(find.text('答对了'), findsOneWidget);
      await tester.tap(find.text('这道题有问题'));
      await h.settle(10);
      await tester.tap(find.text('答案不对'));
      await h.settle(10);

      expect(repository.reports, [
        ('ai-mock00000001', ProblemReportReason.wrongAnswer),
      ]);
      expect(find.text('已反馈'), findsOneWidget);
      expect(find.text('收到了，我们会检查这道题'), findsOneWidget);
      // 报过的题不能再报：点「已反馈」不再弹出理由
      await tester.tap(find.text('已反馈'));
      await h.settle(10);
      expect(find.text('答案不对'), findsNothing);
      expect(repository.reports, hasLength(1));
      await h.finish();
    });

    testWidgets('题库的题没有「AI 生成」；答错的反馈里同样有「这道题有问题」', (tester) async {
      final h = await startSession(tester);
      expect(find.text('AI 生成'), findsNothing);
      await answerCurrent(h, correct: false);
      expect(find.text('还差一点'), findsOneWidget);
      expect(find.text('这道题有问题'), findsOneWidget);
      await h.finish();
    });
  });
}
