import 'dart:async';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/tutor_preparing_view.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/widgets/problem_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_harness.dart' show disableAnimationsFor;
import '../../support/app_harness.dart';

/// 由测试手动推送事件的讲题服务：什么时候开始回话由测试决定。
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

/// 讲解前的全屏 AI 过程页（docs/product/features/tutor.md「讲解前的全屏 AI 过程页」）。
void main() {
  const stem = Problem(
    id: 'p1',
    type: ProblemType.choice,
    stem: '小明有 12 个苹果，吃了 5 个，还剩几个？',
    options: [
      ProblemOption(key: 'a', text: '五个'),
      ProblemOption(key: 'b', text: '七个'),
    ],
  );
  const photo = Problem(
    id: 'p2',
    stem: '这道题的文字不该出现在过程页上',
    imagePath: 'problems/p2.jpg',
  );
  final long = Problem(
    id: 'p3',
    stem: List.generate(
      40,
      (i) => '第 ${i + 1} 句：为了测量圆形工件的直径，把木块顶在工件两侧。',
    ).join('\n'),
  );

  const plan = TutorActivity(
    id: 'a1',
    skill: 'tutor.plan',
    operation: 'prepare',
    state: 'completed',
  );
  const solve = TutorActivity(
    id: 'a2',
    skill: 'tutor.solve',
    operation: 'run',
    state: 'running',
  );
  const failed = TutorActivity(
    id: 'a3',
    skill: 'tutor.review_question',
    operation: 'run',
    state: 'failed',
  );
  const background = TutorActivity(
    id: 'a4',
    skill: 'tutor.review_question',
    operation: 'run',
    state: 'background',
  );

  Widget app(Widget child, {TextScaler textScaler = TextScaler.noScaling}) =>
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: textScaler),
            child: AppDesignScope(child: c!),
          ),
          home: child,
        ),
      );

  /// 摆上 [child]，等标题逐字显示、新的一行升起这些都走完。
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1180, 820),
    TextScaler textScaler = TextScaler.noScaling,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(child, textScaler: textScaler));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  /// 换一个 [child] 但不走时间：看动画走到一半的样子。
  Future<void> swap(WidgetTester tester, Widget child) =>
      tester.pumpWidget(app(child));

  TutorPreparingView view({
    Problem problem = stem,
    List<TutorActivity> activities = const [],
    String? statusText,
    VoidCallback? onBack,
  }) => TutorPreparingView(
    problem: problem,
    activities: activities,
    statusText: statusText,
    onBack: onBack ?? () {},
  );

  Finder rich(String text) => find.text(text, findRichText: true);

  group('全屏过程页', () {
    testWidgets('标题、说明、题目（题干和选项）都在；还没有任何活动时不编造步骤', (tester) async {
      await pump(tester, view());
      expect(rich('正在理解你的问题'), findsOneWidget);
      expect(find.text('先读懂题目，再想好怎么带你做'), findsOneWidget);
      expect(find.text('题目'), findsOneWidget);
      expect(rich('小明有 12 个苹果，吃了 5 个，还剩几个？'), findsOneWidget);
      expect(rich('A. 五个'), findsOneWidget);
      expect(rich('B. 七个'), findsOneWidget);
      // 只有最上面那本书（书页里的光），没有任何一行步骤，也没有大星光
      expect(find.byType(AiStatusLine), findsNothing);
      expect(find.byType(BookGlow), findsOneWidget);
      expect(find.byType(AiSparkle), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('现行网关的技能名有自己的一句，不落到通用说法', (tester) async {
      await pump(
        tester,
        view(
          activities: const [
            TutorActivity(
              id: 'b1',
              skill: 'problem.solve',
              operation: 'model',
              state: 'completed',
            ),
            TutorActivity(
              id: 'b2',
              skill: 'explain.script',
              operation: 'model',
              state: 'running',
            ),
          ],
        ),
      );
      final lines = tester
          .widgetList<AiStatusLine>(find.byType(AiStatusLine))
          .toList();
      expect(lines.map((line) => line.label), ['独立核对题目', '生成讲解']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('每一条活动一行：做完的打 ✓，正在做的是星光，失败和转后台的写清楚', (tester) async {
      await pump(
        tester,
        view(activities: const [plan, solve, failed, background]),
      );
      final lines = tester
          .widgetList<AiStatusLine>(find.byType(AiStatusLine))
          .toList();
      expect(lines.map((line) => line.label), [
        '准备当前题的讲解',
        '独立核对题目',
        '核验接下来的问题 · 本次尝试未完成',
        '核验接下来的问题 · 后台继续核验',
      ]);
      expect(lines.map((line) => line.running), [false, true, false, false]);
      expect(lines.map((line) => line.doneIcon), [
        AppIcons.check,
        AppIcons.check,
        AppIcons.hint,
        AppIcons.hint,
      ]);
      // 书 + 正在做的那一行的小星光（大星光已经去掉）
      expect(find.byType(BookGlow), findsOneWidget);
      expect(find.byType(AiSparkle), findsOneWidget);
      expect(find.byIcon(AppIcons.check), findsOneWidget);
      expect(find.byIcon(AppIcons.hint), findsNWidgets(2));
    });

    testWidgets('活动的一句话和讲题页的思考行用同一套标签（教学安排优先）', (tester) async {
      await pump(
        tester,
        view(
          activities: const [
            TutorActivity(
              id: 'a9',
              skill: 'tutor.decide',
              operation: 'run',
              state: 'running',
              summary: '先带你找出已知条件',
            ),
          ],
        ),
      );
      expect(rich('先带你找出已知条件'), findsOneWidget);
      expect(rich('选择适合你的讲法'), findsNothing);
    });

    testWidgets('网关还没有发出活动：有一句状态说明就显示成进行中的一行；有了活动就不用它', (tester) async {
      await pump(tester, view(statusText: '正在看题…'));
      final line = tester.widget<AiStatusLine>(find.byType(AiStatusLine));
      expect(line.label, '正在看题…');
      expect(line.running, isTrue);

      await pump(tester, view(statusText: '正在看题…', activities: const [plan]));
      expect(
        tester
            .widgetList<AiStatusLine>(find.byType(AiStatusLine))
            .map((line) => line.label),
        ['准备当前题的讲解'],
      );
    });

    testWidgets('题目有原图：用图，不再显示题干文字', (tester) async {
      await pump(tester, view(problem: photo));
      expect(find.byType(ProblemImage), findsOneWidget);
      expect(find.byType(ProblemView), findsNothing);
      expect(rich('这道题的文字不该出现在过程页上'), findsNothing);
      expect(find.text('题目'), findsOneWidget);
    });

    bool fades(Widget w) =>
        w is DecoratedBox &&
        w.decoration is BoxDecoration &&
        (w.decoration as BoxDecoration).gradient != null;
    Rect clipRect(WidgetTester tester) => tester.getRect(
      find.byWidgetPredicate(
        (w) =>
            w is SingleChildScrollView &&
            w.physics is NeverScrollableScrollPhysics,
      ),
    );

    testWidgets('横屏左右排：左边书本和标题，右边步骤卡在上、题目卡在下（同一种卡片）；两栏上下居中，返回悬浮在左上角', (
      tester,
    ) async {
      await pump(tester, view(activities: const [plan, solve]));
      final book = tester.getRect(find.byType(BookGlow));
      final title = tester.getRect(rich('正在理解你的问题'));
      final steps = tester.getRect(find.byType(AiStatusLine).first);
      final card = tester.getRect(
        find.ancestor(
          of: find.text('题目'),
          matching: find.byType(AiProcessCard),
        ),
      );
      expect(card.left, greaterThan(book.right));
      expect(card.left, greaterThan(title.right));
      // 步骤卡挪到右栏：在题目卡上面，和它左右对齐
      expect(steps.left, greaterThanOrEqualTo(card.left));
      expect(steps.right, lessThanOrEqualTo(card.right));
      expect(steps.bottom, lessThan(card.top));
      ShapeDecoration cardOf(Finder child) =>
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: child,
                          matching: find.byWidgetPredicate(
                            (w) =>
                                w is DecoratedBox &&
                                w.decoration is ShapeDecoration,
                          ),
                        )
                        .first,
                  )
                  .decoration
              as ShapeDecoration;
      final stepsCard = cardOf(find.byType(AiStatusLine).first);
      final problemCard = cardOf(find.text('题目'));
      expect(stepsCard.color, problemCard.color);
      expect(stepsCard.shape, problemCard.shape);
      // 不分上下两块：右栏和书本在同一高度范围里
      expect(card.top, lessThan(book.bottom));
      expect(card.bottom, greaterThan(book.top));
      expect(find.byType(ThinkingBackground), findsOneWidget);
      final back = find.widgetWithIcon(AppIconButton, AppIcons.arrowBack);
      expect(tester.widget<AppIconButton>(back).kind, AppIconButtonKind.paper);
      final corner = tester.getRect(back);
      expect(corner.left, lessThan(AppSpacing.xl));
      expect(corner.top, lessThan(AppSpacing.xl));
      // 内容都在返回按钮那一条的右边，不会和它叠在一起
      expect(book.left, greaterThan(corner.right));
      expect(title.left, greaterThan(corner.right));
    });

    testWidgets('竖屏上下排：题目卡在标题下面，返回照样悬浮在左上角', (tester) async {
      await pump(tester, view(), size: const Size(820, 1180));
      final title = tester.getRect(rich('正在理解你的问题'));
      final card = tester.getRect(find.byType(AiProcessCard));
      expect(card.top, greaterThan(title.bottom));
      final corner = tester.getRect(
        find.widgetWithIcon(AppIconButton, AppIcons.arrowBack),
      );
      expect(corner.topLeft.dx, lessThan(AppSpacing.xl));
      expect(find.byType(BookGlow).hitTestable(), findsOneWidget);
      expect(
        tester.getRect(find.byType(BookGlow)).top,
        greaterThan(corner.bottom),
      );
    });

    testWidgets('长题：横屏卡片最高到栏高，超出的往下渐隐；短题原样显示，没有渐隐', (tester) async {
      await pump(tester, view(problem: long));
      final clip = clipRect(tester);
      expect(clip.top, greaterThanOrEqualTo(0));
      expect(clip.bottom, lessThanOrEqualTo(820 - AppSpacing.xxl + 0.5));
      expect(clip.height, greaterThan(820 * 0.38), reason: '左右排不再压到 38%');
      expect(find.byWidgetPredicate(fades), findsOneWidget);

      await pump(tester, view());
      expect(find.byWidgetPredicate(fades), findsNothing);
    });

    testWidgets('长题：竖屏卡片最高占窗口高度的 38%，超出的往下渐隐', (tester) async {
      await pump(tester, view(problem: long), size: const Size(820, 1180));
      expect(
        clipRect(tester).height,
        lessThanOrEqualTo(1180 * AiProcessCard.stackedShare + 0.5),
      );
      expect(find.byWidgetPredicate(fades), findsOneWidget);
    });

    testWidgets('点返回：交给页面处理（和讲题页的返回一样）', (tester) async {
      var backs = 0;
      await pump(tester, view(onBack: () => backs++));
      await tester.tap(find.byIcon(AppIcons.arrowBack));
      await tester.pump(const Duration(milliseconds: 300));
      expect(backs, 1);
    });

    testWidgets('读屏：标题和当前这一步连着读，是实时区域', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, view(activities: const [plan, solve]));
      expect(find.bySemanticsLabel('正在理解你的问题，独立核对题目'), findsOneWidget);
      await pump(tester, view());
      expect(find.bySemanticsLabel('正在理解你的问题'), findsOneWidget);
      handle.dispose();
    });

    for (final (name, size, scale) in [
      ('横屏 130% 字号', const Size(1180, 820), 1.3),
      ('竖屏窄窗 130% 字号', const Size(390, 844), 1.3),
      ('很矮的窗口 130% 字号', const Size(800, 480), 1.3),
    ]) {
      testWidgets('$name：不溢出，整页能滚到题目', (tester) async {
        await pump(
          tester,
          view(activities: const [plan, solve, failed, background]),
          size: size,
          textScaler: TextScaler.linear(scale),
        );
        expect(tester.takeException(), isNull);
        await tester.dragUntilVisible(
          find.text('题目'),
          find.byType(SingleChildScrollView).first,
          const Offset(0, -80),
        );
        expect(find.text('题目'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('开着"减少动态效果"：星光、扫光都不动，文字一开始就是完整的', (tester) async {
      disableAnimationsFor(tester);
      await pump(tester, view(activities: const [plan, solve]));
      expect(tester.binding.transientCallbackCount, 0);
      expect(rich('正在理解你的问题'), findsOneWidget);
      expect(rich('独立核对题目'), findsOneWidget);
    });
  });

  group('盖在讲题页上面', () {
    var underTaps = 0;
    setUp(() => underTaps = 0);

    /// 整屏撒几个点：页面中间、四个角附近、内容上下的空白。
    const spots = [
      Offset(590, 410),
      Offset(1150, 60),
      Offset(30, 790),
      Offset(1150, 790),
      Offset(590, 30),
      Offset(120, 400),
    ];
    Future<void> tapAll(WidgetTester tester) async {
      for (final spot in spots) {
        await tester.tapAt(spot);
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Widget host({required bool active, VoidCallback? onBack}) => Stack(
      fit: StackFit.expand,
      children: [
        // 下面的"讲题页"：整屏都接点击，覆盖层有没有接住就看它收到了几次
        GestureDetector(
          key: const ValueKey('under'),
          behavior: HitTestBehavior.opaque,
          onTap: () => underTaps++,
          child: const SizedBox.expand(),
        ),
        TutorPreparingOverlay(
          active: active,
          problem: stem,
          activities: const [plan, solve],
          onBack: onBack ?? () {},
        ),
      ],
    );

    testWidgets('盖着的时候：下面的页面点不到；撤掉的时候：淡出，淡出期间点得到下面', (tester) async {
      await pump(tester, host(active: true));
      expect(find.byType(TutorPreparingView), findsOneWidget);
      await tapAll(tester);
      expect(underTaps, 0, reason: '过程页盖着，点到它的空白处不能落到下面的页面上');

      await swap(tester, host(active: false));
      // 淡出的第一帧：过程页还在，已经不挡点击了
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(TutorPreparingView), findsOneWidget);
      final fade = tester.widget<FadeTransition>(
        find.descendant(
          of: find.byType(TutorPreparingOverlay),
          matching: find.byType(FadeTransition),
        ),
      );
      expect(fade.opacity.value, inExclusiveRange(0.0, 1.0));
      await tester.tapAt(const Offset(590, 410));
      expect(underTaps, 1, reason: '淡出期间不挡点击');
      await tester.pump(const Duration(milliseconds: 300));

      await tester.pump(AppMotion.normal);
      expect(find.byType(TutorPreparingView), findsNothing);
    });

    testWidgets('淡出时轻轻放大一点点', (tester) async {
      await pump(tester, host(active: true));
      await swap(tester, host(active: false));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final scale = tester.widget<ScaleTransition>(
        find.descendant(
          of: find.byType(TutorPreparingOverlay),
          matching: find.byType(ScaleTransition),
        ),
      );
      expect(scale.scale.value, inExclusiveRange(1.0, 1.05));
    });

    testWidgets('一开始就不需要（恢复旧会话）：什么都不画', (tester) async {
      await pump(tester, host(active: false));
      expect(find.byType(TutorPreparingView), findsNothing);
      await tester.tapAt(const Offset(590, 410));
      expect(underTaps, 1);
    });

    testWidgets('重试之后又在等第一段讲解：重新盖上', (tester) async {
      await pump(tester, host(active: true));
      await swap(tester, host(active: false));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(TutorPreparingView), findsNothing);

      await swap(tester, host(active: true));
      expect(find.byType(TutorPreparingView), findsOneWidget);
      await tapAll(tester);
      expect(underTaps, 0);
    });

    testWidgets('开着"减少动态效果"：撤掉就是撤掉，不淡出', (tester) async {
      disableAnimationsFor(tester);
      await pump(tester, host(active: true));
      await swap(tester, host(active: false));
      await tester.pump();
      expect(find.byType(TutorPreparingView), findsNothing);
    });
  });

  group('讲题页', () {
    Future<(AppHarness, _ScriptedTutor, String)> open(
      WidgetTester tester, {
      TutorSession Function(TutorSession fresh)? prepare,
    }) async {
      final tutor = _ScriptedTutor();
      final h = AppHarness(tester);
      await h.start(
        overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
      );
      final session = await tester.runAsync(() async {
        final store = h.container.read(tutorSessionRepositoryProvider);
        final fresh = await store.create(stem);
        if (prepare == null) return fresh;
        final changed = prepare(fresh);
        await store.save(changed);
        return changed;
      });
      h.go(AppRoutes.tutor(session!.id));
      await h.settle(6);
      return (h, tutor, session.id);
    }

    void firstReply(_ScriptedTutor tutor) {
      tutor.events
        ..add(const TutorEvent.turnStarted(turnId: 't1'))
        ..add(
          const TutorEvent.blockCompleted(
            turnId: 't1',
            block: TutorBlock.text(id: 'b1', markdown: '先把已知条件找出来。'),
          ),
        )
        ..add(
          const TutorEvent.turnCompleted(
            turnId: 't1',
            phase: TutorPhase.understand,
            awaiting: AwaitingInput(kind: AwaitingKind.text),
            hint: HintState(),
          ),
        );
    }

    testWidgets('新开的讲题：等第一段讲解时盖着过程页，活动一条条出现，讲解到了就露出讲题页', (tester) async {
      final (h, tutor, _) = await open(tester);
      expect(find.byType(TutorPreparingView), findsOneWidget);
      expect(find.text('题目'), findsWidgets);
      expect(find.byType(AiStatusLine), findsNothing);

      tutor.events.add(
        const TutorEvent.status(
          turnId: 't1',
          text: '',
          activity: TutorActivity(
            id: 'a1',
            skill: 'tutor.plan',
            operation: 'prepare',
            state: 'running',
          ),
        ),
      );
      await h.settle(4);
      expect(
        find.descendant(
          of: find.byType(TutorPreparingView),
          matching: find.byType(AiStatusLine),
        ),
        findsOneWidget,
      );

      // 备课好了、开始讲：只有内容块到了才算（回合刚开始、还没有内容时还盖着）
      tutor.events.add(const TutorEvent.turnStarted(turnId: 't1'));
      await h.settle(6);
      expect(find.byType(TutorPreparingView), findsOneWidget);

      tutor.events
        ..add(
          const TutorEvent.blockCompleted(
            turnId: 't1',
            block: TutorBlock.text(id: 'b1', markdown: '先把已知条件找出来。'),
          ),
        )
        ..add(
          const TutorEvent.turnCompleted(
            turnId: 't1',
            phase: TutorPhase.understand,
            awaiting: AwaitingInput(kind: AwaitingKind.text),
            hint: HintState(),
          ),
        );
      await h.settle(10);
      expect(find.byType(TutorPreparingView), findsNothing);
      expect(
        find.textContaining('先把已知条件找出来', findRichText: true),
        findsOneWidget,
      );
      await h.finish();
    });

    testWidgets('同一个技能的模型调用和校验更新同一行：过程页不出现两条一样的提示', (tester) async {
      final (h, tutor, _) = await open(tester);
      // 网关对同一个技能（备课）的占位、模型调用、输出校验用同一个 activity.id、同一句话
      for (final (operation, state) in [
        ('prepare', 'running'),
        ('model', 'running'),
        ('model', 'completed'),
        ('validation', 'running'),
        ('validation', 'completed'),
      ]) {
        tutor.events.add(
          TutorEvent.status(
            turnId: 't1',
            text: '准备这道题的讲解',
            activity: TutorActivity(
              id: 'activity:tutor.plan',
              skill: 'tutor.plan',
              operation: operation,
              state: state,
              summary: '准备这道题的讲解',
            ),
          ),
        );
      }
      await h.settle(6);
      final lines = tester
          .widgetList<AiStatusLine>(
            find.descendant(
              of: find.byType(TutorPreparingView),
              matching: find.byType(AiStatusLine),
            ),
          )
          .toList();
      expect(lines, hasLength(1));
      expect(lines.single.label, '准备这道题的讲解');
      expect(lines.single.running, isFalse);
      await h.finish();
    });

    testWidgets('恢复旧会话（已经讲过几句）：不出现过程页', (tester) async {
      final (h, _, _) = await open(
        tester,
        prepare: (fresh) => fresh.copyWith(
          turns: const [
            TutorTurn(
              id: 't0',
              role: TurnRole.tutor,
              blocks: [TutorBlock.text(id: 'b0', markdown: '上次讲到这里。')],
            ),
          ],
        ),
      );
      expect(find.byType(TutorPreparingView), findsNothing);
      expect(find.textContaining('上次讲到这里', findRichText: true), findsOneWidget);
      await h.finish();
    });

    testWidgets('这一轮出错：过程页撤掉，露出讲题页和重试的提示', (tester) async {
      final (h, tutor, _) = await open(tester);
      expect(find.byType(TutorPreparingView), findsOneWidget);
      tutor.events.addError(Exception('断网了'));
      await h.settle(10);
      expect(find.byType(TutorPreparingView), findsNothing);
      expect(find.text('重试'), findsWidgets);
      await h.finish();
    });

    testWidgets('过程页上点返回：离开讲题页', (tester) async {
      final (h, _, id) = await open(tester);
      expect(h.location, AppRoutes.tutor(id));
      await tester.tap(
        find.descendant(
          of: find.byType(TutorPreparingView),
          matching: find.byIcon(AppIcons.arrowBack),
        ),
      );
      await h.settle(10);
      expect(h.location, isNot(AppRoutes.tutor(id)));
      await h.finish();
    });

    testWidgets('重试以后又在等第一段讲解：过程页重新出现', (tester) async {
      final (h, tutor, _) = await open(tester);
      tutor.events.addError(Exception('断网了'));
      await h.settle(10);
      expect(find.byType(TutorPreparingView), findsNothing);
      await tester.tap(find.text('重试').first);
      await h.settle(4);
      expect(find.byType(TutorPreparingView), findsOneWidget);
      firstReply(tutor);
      await h.settle(10);
      expect(find.byType(TutorPreparingView), findsNothing);
      await h.finish();
    });
  });
}
