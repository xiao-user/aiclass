import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/learning/learning.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/practice/data/mock/mock_practice_repository.dart';
import 'package:aiclass_pad/features/practice/data/practice_providers.dart';
import 'package:aiclass_pad/features/practice/domain/practice_repository.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_generating_page.dart';
import 'package:aiclass_pad/features/practice/presentation/practice_session_page.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers.dart';
import '../../support/app_harness.dart';

/// 网关今天出够了：按需出题一律回 `unavailable` / `cap`。
class _CapRepository extends MockPracticeRepository {
  _CapRepository() : super(latency: Duration.zero);

  int asked = 0;

  @override
  Future<GenerateStatus> generate(GenerateQuery query) async {
    asked++;
    return const GenerateStatus(
      state: GenerateState.unavailable,
      reason: GenerateBlocker.cap,
    );
  }
}

/// 一直在出：已经出好一道，照着请求里的错题出（`focus`），记下每次的出题请求。
class _FocusRepository extends MockPracticeRepository {
  _FocusRepository() : super(latency: Duration.zero);

  final queries = <GenerateQuery>[];

  @override
  Future<GenerateStatus> generate(GenerateQuery query) async {
    queries.add(query);
    return GenerateStatus(
      state: GenerateState.generating,
      ready: 1,
      focus: query.wrong.take(3).toList(),
    );
  }
}

/// 切科目、别的科目的「按章节」和章页面、「正在出题」、图谱跟着科目走（docs/product/features/subjects.md
/// 验收标准 1～3、5、6、8、9）。离线演示用模拟服务：第一次问开始出，下一次问出好。
void main() {
  Future<AppHarness> start(
    WidgetTester tester, {
    Grade grade = Grade.grade7,
    List<Override> overrides = const [],
  }) async {
    final h = AppHarness(tester);
    await h.start(
      grade: grade,
      overrides: [
        // 十一月：上学期
        clockProvider.overrideWithValue(FakeClock(DateTime(2026, 11, 14, 9))),
        ...overrides,
      ],
    );
    return h;
  }

  /// 点科目胶囊，选一科。
  Future<void> pickSubject(AppHarness h, String label) async {
    final trigger = find.byKey(const ValueKey('subject-select'));
    await h.tester.ensureVisible(trigger);
    await h.tester.tap(trigger);
    await h.settle(6);
    await h.tester.tap(find.text(label).last);
    await h.settle(12);
  }

  testWidgets('七年级的科目下拉没有物理、化学；切到语文，按章节只有语文的单元、没有按教材目录', (tester) async {
    final h = await start(tester);
    h.go(AppRoutes.practice);
    await h.settle(16);

    final trigger = find.byKey(const ValueKey('subject-select'));
    expect(trigger, findsOneWidget);
    await tester.tap(trigger);
    await h.settle(6);
    for (final label in ['语文', '英语', '生物学', '历史', '地理', '道德与法治']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('物理'), findsNothing);
    expect(find.text('化学'), findsNothing);
    await tester.tap(find.text('语文').last);
    await h.settle(12);
    expect(h.container.read(practiceSubjectProvider), Subject.chinese);

    // 为你推荐：语文还没有题，主推块是从当前这一章开始
    expect(find.text('从「春、济南的冬天等」开始'), findsOneWidget);

    await tester.tap(find.text('按章节'));
    await h.settle(16);
    expect(find.text('春、济南的冬天等'), findsOneWidget);
    expect(find.text('有理数'), findsNothing);
    expect(find.text('按教材目录'), findsNothing);

    // 切回数学：数学的章和按教材目录都回来
    await pickSubject(h, '数学');
    expect(find.text('有理数'), findsOneWidget);
    expect(find.text('按教材目录'), findsOneWidget);
    await h.finish();
  });

  testWidgets('点开语文的一章：列目录不列题；点一课进「正在出题」，出够 3 道自动开始，题卡带 AI 生成', (tester) async {
    final h = await start(tester);
    h.go(AppRoutes.practiceKp('cn7a-1'));
    await h.settle(16);
    expect(find.text('这一章的目录'), findsOneWidget);
    expect(find.text('这一章的全部题目'), findsNothing);
    // 只显示的栏目没有练习入口
    expect(find.text('热爱写作，学会观察'), findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(
          of: find.text('热爱写作，学会观察'),
          matching: find.byType(AppListTile),
        ),
        matching: find.byIcon(AppIcons.play),
      ),
      findsNothing,
    );

    await tester.ensureVisible(find.text('济南的冬天'));
    await tester.tap(find.text('济南的冬天'));
    await h.settle(20);
    expect(find.byType(PracticeGeneratingPage), findsOneWidget);
    // 和讲题前的过程页同一套样子：有颜色的背景、悬浮的返回，右边是这次出题的卡片
    expect(find.byType(AiProcessPage), findsOneWidget);
    expect(find.byType(ThinkingBackground), findsOneWidget);
    expect(
      find.text('AI 正在为「济南的冬天」出题', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('正在出第 1 道', findRichText: true), findsOneWidget);
    expect(find.text('七上 第一单元'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AiProcessCard),
        matching: find.text('济南的冬天'),
      ),
      findsOneWidget,
    );

    // 3 秒后再问一次：模拟服务出好了，直接开始一组
    await tester.pump(PracticeGeneratingPage.pollEvery);
    await h.settle(16);
    expect(find.byType(PracticeGeneratingPage), findsNothing);
    expect(find.byType(PracticeSessionPage), findsOneWidget);
    expect(h.location, AppRoutes.practiceSession);
    expect(find.text('AI 生成'), findsWidgets);
    await h.finish();
  });

  testWidgets('照着错题出：带上这一科做错还没做对的题，右边列出照着出的错题', (tester) async {
    final repository = _FocusRepository();
    final h = await start(
      tester,
      overrides: [practiceRepositoryProvider.overrideWithValue(repository)],
    );
    final at = DateTime(2026, 11, 14, 8);
    PracticeRecord wrong(String id, String kp, int minute) => PracticeRecord(
      id: 'r-$id',
      problemId: id,
      kpIds: [kp],
      outcome: PracticeOutcome.wrong,
      difficulty: 2,
      type: ProblemType.choice,
      source: PracticeSource.chapter,
      at: at.add(Duration(minutes: minute)),
    );
    const stem = '《济南的冬天》开头拿济南和北平、伦敦作比较，是为了突出什么？';
    // 写库要在真的异步里做：假时钟里等不到数据库的结果
    await tester.runAsync(() async {
      final service = await h.container.read(learningServiceProvider.future);
      await service.record(wrong('ai-jinan-1', 'cn7a-1', 1));
      await service.record(wrong('m-1', 'm7a-rational', 2)); // 数学的错题不带
      await h.container
          .read(mistakeRepositoryProvider)
          .save(
            MistakeEntry(
              id: 'mistake-1',
              problem: const Problem(id: 'ai-jinan-1', stem: stem),
              source: MistakeSource.practice,
              knowledgePointIds: const ['cn7a-1'],
              createdAt: at,
              review: ReviewState(dueAt: at),
            ),
          );
    });

    h.go(AppRoutes.practiceGenerating('cn7a-1', skill: 'cn7a-1.2'));
    await h.settle(20);
    final query = repository.queries.last;
    expect(query.wrong, ['ai-jinan-1']);
    expect(query.skill, 'cn7a-1.2');
    expect(find.text('照着你做错的题出'), findsOneWidget);
    expect(find.text(stem), findsOneWidget);
    expect(find.text('第 1 道出好了', findRichText: true), findsOneWidget);
    expect(find.text('正在出第 2 道', findRichText: true), findsOneWidget);
    await h.finish();
  });

  testWidgets('网关今天出够了：不卡在等待页，退回并提示', (tester) async {
    final repository = _CapRepository();
    final h = await start(
      tester,
      overrides: [practiceRepositoryProvider.overrideWithValue(repository)],
    );
    h.go(AppRoutes.practiceKp('his7a-1'));
    await h.settle(16);
    await tester.tap(find.text('练这一章'));
    await h.settle(16);
    expect(find.byType(PracticeGeneratingPage), findsNothing);
    expect(h.location, AppRoutes.practiceKp('his7a-1'));
    expect(find.text('今天出的题够多了，明天再来'), findsOneWidget);
    expect(repository.asked, greaterThanOrEqualTo(1));
    await h.finish();
  });

  testWidgets('图谱里切到历史：只显示历史的单元；练习页的科目跟着变', (tester) async {
    final h = await start(tester);
    h.go(AppRoutes.graph);
    await h.settle(24);
    await pickSubject(h, '历史');
    await h.settle(12);
    expect(h.container.read(practiceSubjectProvider), Subject.history);
    expect(
      find.textContaining('史前时期：原始社会与中华文明的起源', findRichText: true),
      findsWidgets,
    );
    expect(find.textContaining('有理数', findRichText: true), findsNothing);
    await h.finish();
  });
}
