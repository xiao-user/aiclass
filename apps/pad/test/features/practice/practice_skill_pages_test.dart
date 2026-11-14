import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/analytics/analytics.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/graph/presentation/graph_selection.dart';
import 'package:aiclass_pad/features/graph/presentation/widgets/skill_list.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_bank.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_flow_controller.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/widgets/problem_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/graph_controls.dart';

class _RecordingAnalytics implements Analytics {
  final events = <({String name, Map<String, Object?> props})>[];

  @override
  void track(String event, [Map<String, Object?> properties = const {}]) =>
      events.add((name: event, props: properties));

  List<Map<String, Object?>> of(String name) => [
    for (final e in events)
      if (e.name == name) e.props,
  ];
}

/// 「练这个细则」从图谱的细则详情进入：详情里的三个按钮、做题页上的细则标签、小结里的一行说明。
/// 选题的规则在 practice_skill_test.dart（模拟服务）和网关的测试里。
void main() {
  late _RecordingAnalytics analytics;

  setUp(() => analytics = _RecordingAnalytics());

  /// 打开默认细则图谱。
  Future<AppHarness> startOnGraph(
    WidgetTester tester, {
    Size size = const Size(1180, 820),
    List<Override> overrides = const [],
  }) async {
    final h = AppHarness(tester);
    await h.start(
      size: size,
      grade: Grade.grade7,
      overrides: [analyticsProvider.overrideWithValue(analytics), ...overrides],
    );
    h.go(AppRoutes.graph);
    await h.settle(24);
    await clearGraphSelection(h);
    return h;
  }

  /// 点一个细则，等它的详情出来。
  Future<void> openSkill(AppHarness h, String name) async {
    await h.tester.tap(find.text(name));
    await h.settle(24);
  }

  /// 用模拟题库里的标准答案作答当前这一题，点「检查」。
  Future<void> answer(AppHarness h) async {
    final flow = h.container.read(practiceFlowProvider) as FlowActive;
    final entry = mockBank.firstWhere((e) => e.id == flow.planned.id);
    if (entry.type == ProblemType.choice) {
      await h.tester.ensureVisible(find.text(entry.answer.toUpperCase()));
      await h.tester.tap(find.text(entry.answer.toUpperCase()));
    } else {
      await h.tester.enterText(find.byType(EditableText).first, entry.answer);
    }
    await h.settle(4);
    await h.tester.ensureVisible(find.text('检查'));
    await h.tester.tap(find.text('检查'));
    await h.settle(10);
  }

  /// 一直做到小结页。
  Future<void> finishSet(AppHarness h) async {
    final total = (h.container.read(practiceFlowProvider) as FlowActive).total;
    for (var i = 0; i < total; i++) {
      await answer(h);
      final next = find.text(i == total - 1 ? '看小结' : '继续');
      await h.tester.ensureVisible(next);
      await h.tester.tap(next);
      await h.settle(20);
    }
    await h.settle(30);
  }

  FlowActive active(AppHarness h) =>
      h.container.read(practiceFlowProvider) as FlowActive;

  group('图谱里的细则详情', () {
    testWidgets('三个操作在同一蓝色内容块内复用系统主次按钮', (tester) async {
      final h = await startOnGraph(tester);
      await openSkill(h, '相反数');

      expect(find.text('练这个细则'), findsOneWidget);
      expect(find.text('练这一章'), findsOneWidget);
      expect(find.text('看这一章的题'), findsOneWidget);
      final skill = tester.getRect(find.text('练这个细则'));
      final chapter = tester.getRect(find.text('练这一章'));
      final browse = tester.getRect(find.text('看这一章的题'));
      expect(skill.top, lessThan(chapter.top));
      expect(chapter.top, browse.top);
      expect(chapter.right, lessThan(browse.left));
      final buttons = [
        tester.widget<AppButton>(find.widgetWithText(AppButton, '练这个细则')),
        tester.widget<AppButton>(find.widgetWithText(AppButton, '练这一章')),
        tester.widget<AppButton>(find.widgetWithText(AppButton, '看这一章的题')),
      ];
      expect(buttons.map((b) => b.kind), [
        AppButtonKind.filled,
        AppButtonKind.filled,
        AppButtonKind.filled,
      ]);
      expect(buttons.map((b) => b.onColor), [true, false, false]);
      expect(
        buttons.every((b) => b.size == AppButtonSize.medium),
        isTrue,
        reason: '复用系统按钮的 medium 尺寸',
      );
      for (final label in ['练这个细则', '练这一章', '看这一章的题']) {
        expect(
          find.ancestor(of: find.text(label), matching: find.byType(HubBlock)),
          findsOneWidget,
          reason: '按钮与概览、完整详情共用一个蓝色块',
        );
        expect(
          tester.widget<HubBlock>(
            find.ancestor(
              of: find.text(label),
              matching: find.byType(HubBlock),
            ),
          ),
          same(
            tester.widget<HubBlock>(
              find.ancestor(
                of: find.byType(HubMasteryValue),
                matching: find.byType(HubBlock),
              ),
            ),
          ),
        );
        expect(
          find.ancestor(
            of: find.text(label),
            matching: find.byType(AppLightScope),
          ),
          findsNothing,
          reason: '沿用当前系统主题，不为按钮再套一层主题',
        );
      }
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('点「练这个细则」：先出标着它的题，题卡上面写「练：相反数」，埋点记下来', (tester) async {
      final h = await startOnGraph(tester);
      await openSkill(h, '相反数');
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);

      final flow = active(h);
      expect(flow.session.plan.skill, 'm7a-rational.opposite-number');
      expect(flow.session.plan.skillMatched, 1);
      expect(flow.planned.id, 'mock-rat-2'); // 主要考相反数的那一道，不是最简单的
      expect(find.text('检查'), findsOneWidget);
      expect(find.text('练：相反数'), findsOneWidget);
      expect(find.textContaining('没有专门的题'), findsNothing);
      expect(
        tester.getRect(find.text('练：相反数')).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(ProblemView)).top),
        reason: '细则标签在题卡上面',
      );

      expect(analytics.of('graph_skill_practice'), [
        {'skill_id': 'm7a-rational.opposite-number'},
      ]);
      expect(analytics.of('skill_practice_start'), [
        {'skill_id': 'm7a-rational.opposite-number', 'matched': 1},
      ]);
      await h.finish();
    });

    testWidgets('这个细则没有专门的题：提示一句，照样给这一章的题，不挂细则标签', (tester) async {
      final h = await startOnGraph(tester);
      await openSkill(h, '正数与负数'); // 模拟题库里没有题标着它
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);

      expect(find.text('这个细则暂时没有专门的题，先给你这一章的题'), findsOneWidget);
      final flow = active(h);
      expect(flow.session.plan.skill, isNull);
      expect(flow.session.plan.focusKp, 'm7a-rational');
      expect(find.text('检查'), findsOneWidget);
      expect(find.textContaining('练：'), findsNothing);
      expect(analytics.of('skill_practice_start'), [
        {'skill_id': 'm7a-rational.positive-negative', 'matched': 0},
      ]);
      await h.finish();
    });

    testWidgets('点「练这一章」：整章的题，不挂细则标签，也没有细则的埋点', (tester) async {
      final h = await startOnGraph(tester);
      await openSkill(h, '相反数');
      await tester.ensureVisible(find.text('练这一章'));
      await h.settle(8);
      await tester.tap(find.text('练这一章'));
      await h.settle(30);

      final flow = active(h);
      expect(flow.session.plan.skill, isNull);
      expect(flow.session.plan.skillMatched, 0);
      // 整章从易到难
      expect(flow.planned.id, isNot('mock-rat-2'));
      expect(find.text('检查'), findsOneWidget);
      expect(find.textContaining('练：'), findsNothing);
      expect(find.textContaining('没有专门的题'), findsNothing);
      expect(analytics.of('skill_practice_start'), isEmpty);
      expect(analytics.of('graph_skill_practice'), isEmpty);
      await h.finish();
    });
  });

  group('做完一组', () {
    testWidgets('小结里说这一组有几题直接练它，其余是这一章的题', (tester) async {
      final h = await startOnGraph(tester);
      await openSkill(h, '绝对值'); // 主要考它的 1 道、解答里用到它的 1 道，这一章一共 3 道
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);
      expect(find.text('练：绝对值'), findsOneWidget);
      expect(active(h).session.plan.skillMatched, 2);

      await finishSet(h);
      expect(find.text('掌握度变化'), findsOneWidget);
      expect(find.text('这一组 2 题直接练「绝对值」，其余是这一章的题'), findsOneWidget);
      // 小结里不再有做题时的标签
      expect(find.text('练：绝对值'), findsNothing);
      await h.finish();
    });

    testWidgets('整组都标着它：小结说这一组都在练它', (tester) async {
      // 这个题库里这一章只有两道题，都和绝对值有关
      final bank = [
        for (final e in mockBank)
          if (e.id == 'mock-rat-3' || e.id == 'mock-rat-2') e,
      ];
      final h = await startOnGraph(
        tester,
        overrides: [
          practiceRepositoryProvider.overrideWithValue(
            MockPracticeRepository(latency: Duration.zero, bank: bank),
          ),
        ],
      );
      await openSkill(h, '绝对值');
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);
      expect(active(h).total, 2);
      expect(active(h).session.plan.skillMatched, 2);

      await finishSet(h);
      expect(find.text('这一组 2 题都在练「绝对值」'), findsOneWidget);
      await h.finish();
    });

    testWidgets('练这一章做完的小结：没有细则那一行', (tester) async {
      final h = await startOnGraph(tester);
      await openSkill(h, '绝对值');
      await tester.ensureVisible(find.text('练这一章'));
      await h.settle(8);
      await tester.tap(find.text('练这一章'));
      await h.settle(30);

      await finishSet(h);
      expect(find.text('掌握度变化'), findsOneWidget);
      expect(find.textContaining('直接练「'), findsNothing);
      expect(find.textContaining('都在练「'), findsNothing);
      await h.finish();
    });
  });

  group('窄窗口 + 大字号', () {
    testWidgets('从底部升起的详情里能练这个细则；标签和小结里的说明都放得下', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final h = await startOnGraph(tester, size: const Size(480, 900));
      // 列表是按需构建的：滚到这个细则再点
      await tester.scrollUntilVisible(
        find.text('绝对值'),
        120,
        scrollable: find.descendant(
          of: find.byType(SkillList),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.ensureVisible(find.text('绝对值'));
      await h.settle(4);
      await openSkill(h, '绝对值');

      await tester.ensureVisible(find.text('练这个细则'));
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);
      expect(find.text('练：绝对值'), findsOneWidget);
      expect(
        tester.getRect(find.text('练：绝对值')).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(ProblemView)).top),
      );
      expect(tester.takeException(), isNull);

      await finishSet(h);
      expect(find.text('这一组 2 题直接练「绝对值」，其余是这一章的题'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
    });
  });

  group('逐题模式（AI 精准学第一版，编译参数 ADAPTIVE_PRACTICE）', () {
    const stopLines = {
      AdaptiveStopReason.mastered: '这个细则有把握了，这一组提前结束',
      AdaptiveStopReason.spinning: '这个细则练了不少还没上去，先看看讲解，过几天再练',
      AdaptiveStopReason.tooHard: '剩下的题对你还偏难，先看看讲解再练',
      AdaptiveStopReason.exhausted: '这个细则的题都做过了',
      AdaptiveStopReason.offline: '下一题没取到，这一组先到这里',
    };

    testWidgets('开着：「练这个细则」一道一道推，做完小结说为什么结束', (tester) async {
      final h = await startOnGraph(
        tester,
        overrides: [adaptivePracticeProvider.overrideWithValue(true)],
      );
      // 这个细则不在默认显示的那一章：直接选中它，详情面板照样出来
      h.container
          .read(graphSelectionProvider.notifier)
          .select('m7a-linear-eq.solve-basic');
      await h.settle(24);
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);

      final flow = active(h);
      expect(flow.session.plan.adaptive, isTrue);
      expect(flow.session.plan.skill, 'm7a-linear-eq.solve-basic');
      expect(flow.session.plan.problems, hasLength(1));
      expect(flow.total, 6, reason: '进度条按这一组最多几题画');
      expect(flow.planned.selection, isNotNull);
      expect(find.text('练：解简单的一元一次方程'), findsOneWidget);
      expect(analytics.of('skill_practice_start'), [
        {
          'skill_id': 'm7a-linear-eq.solve-basic',
          'matched': 1,
          'adaptive': true,
        },
      ]);

      // 一直做到小结：题是一道一道接上来的
      var answered = 0;
      while (h.container.read(practiceFlowProvider) is FlowActive) {
        expect(active(h).index, answered);
        await answer(h);
        answered++;
        final summary = find.text('看小结');
        final next = summary.evaluate().isNotEmpty ? summary : find.text('继续');
        await tester.ensureVisible(next);
        await tester.tap(next);
        await h.settle(30);
        expect(answered, lessThanOrEqualTo(6));
      }
      await h.settle(30);
      final result =
          (h.container.read(practiceFlowProvider) as FlowDone).result;
      expect(answered, greaterThan(1));
      expect(result.session.size, answered);
      expect(result.stop, isNotNull);
      final line = stopLines[result.stop];
      if (line != null) expect(find.text(line), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
    });

    testWidgets('开着但这个细则的题不够：照旧推一组', (tester) async {
      final h = await startOnGraph(
        tester,
        overrides: [adaptivePracticeProvider.overrideWithValue(true)],
      );
      await openSkill(h, '相反数');
      await tester.ensureVisible(find.text('练这个细则'));
      await h.settle(8);
      await tester.tap(find.text('练这个细则'));
      await h.settle(30);

      final flow = active(h);
      expect(flow.session.plan.adaptive, isFalse);
      expect(flow.session.plan.skill, 'm7a-rational.opposite-number');
      expect(flow.planned.id, 'mock-rat-2');
      expect(analytics.of('skill_practice_start'), [
        {'skill_id': 'm7a-rational.opposite-number', 'matched': 1},
      ]);
      await h.finish();
    });
  });
}
