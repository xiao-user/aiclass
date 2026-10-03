import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/settings/data/bank_browser_repository.dart';
import 'package:aiclass_pad/features/settings/presentation/bank_browser_controller.dart';
import 'package:aiclass_pad/features/settings/presentation/bank_browser_page.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Problem _problem(int n, {Grade grade = Grade.grade8, bool figure = false}) =>
    Problem(
      id: 'cmm-$n',
      grade: grade,
      type: ProblemType.choice,
      stem: '第 $n 题的题干文字',
      options: const [
        ProblemOption(key: 'a', text: '1'),
        ProblemOption(key: 'b', text: '2'),
      ],
      figures: figure
          ? [ProblemFigure(id: 'fig1', url: '/v1/problems/figures/cmm-$n.jpg')]
          : const [],
      bankHit: true,
    );

/// 假的题库：共 [total] 道，题号 cmm-1 起；记下每次请求的条件。
class _FakeBank implements BankBrowserRepository {
  _FakeBank({this.total = 3, this.error});

  final int total;
  final Object? error;
  final calls = <(BankFilter, int, int)>[];

  @override
  Future<BankPage> browse(
    BankFilter filter, {
    int offset = 0,
    required int limit,
  }) async {
    calls.add((filter, offset, limit));
    if (error != null) throw error!;
    final end = (offset + limit).clamp(0, total);
    return BankPage(
      total: total,
      problems: [
        for (var n = offset + 1; n <= end; n++)
          _problem(n, figure: n.isEven, grade: filter.grade ?? Grade.grade8),
      ],
    );
  }
}

/// 假的会话仓库：只实现开始讲题用到的 create。
class _FakeSessions extends Fake implements TutorSessionRepository {
  final created = <Problem>[];

  @override
  Future<TutorSession> create(Problem problem) async {
    created.add(problem);
    return TutorSession(
      id: 'sess-${created.length}',
      problem: problem,
      startedAt: DateTime(2026, 10, 3),
    );
  }
}

class _Harness {
  _Harness(this.bank, this.sessions, this.router);

  final _FakeBank bank;
  final _FakeSessions sessions;
  final GoRouter router;
}

Future<_Harness> _open(
  WidgetTester tester, {
  _FakeBank? bank,
  int Function(int)? random,
}) async {
  // 横屏 iPad 的大小；默认的 800×600 放不下筛选条和几张题卡
  tester.view
    ..physicalSize = const Size(1180, 820)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final fakeBank = bank ?? _FakeBank();
  final sessions = _FakeSessions();
  final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(path: '/', builder: (_, _) => const BankBrowserPage()),
      GoRoute(
        path: '/home/tutor/:id',
        builder: (_, state) => Text('讲题页 ${state.pathParameters['id']}'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bankBrowserRepositoryProvider.overrideWithValue(fakeBank),
        tutorSessionRepositoryProvider.overrideWithValue(sessions),
        if (random != null) bankRandomIndexProvider.overrideWithValue(random),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light(),
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...AppDesignScope.localizationsDelegates,
        ],
        builder: (context, child) => AppDesignScope(child: child!),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return _Harness(fakeBank, sessions, router);
}

Finder _chip(String label) => find.widgetWithText(AppChip, label);

void main() {
  testWidgets('进来先加载第一页：题号、年级、题型、配图数都显示出来', (tester) async {
    final h = await _open(tester);

    expect(find.text('题库浏览'), findsOneWidget);
    expect(find.text('共 3 道，已显示 3 道'), findsOneWidget);
    expect(find.text('第 1 题的题干文字'), findsOneWidget);
    expect(find.text('cmm-2'), findsOneWidget);
    expect(find.text('八年级'), findsNWidgets(4)); // 筛选条一个 + 三张题卡
    expect(find.text('选择题'), findsNWidgets(4)); // 筛选条一个 + 三张题卡
    expect(find.text('1 张图'), findsOneWidget); // 只有 cmm-2 带图
    expect(h.bank.calls.single, (const BankFilter(), 0, 30));
    expect(find.text('再加载 30 道'), findsNothing);
  });

  testWidgets('点年级、题型、有无配图的标签：带着条件从第一页重新加载，再点一次取消', (tester) async {
    final h = await _open(tester);

    await tester.tap(_chip('七年级'));
    await tester.pumpAndSettle();
    expect(h.bank.calls.last.$1.grade, Grade.grade7);
    expect(h.bank.calls.last.$2, 0);

    await tester.tap(_chip('填空题'));
    await tester.pumpAndSettle();
    await tester.tap(_chip('有配图'));
    await tester.pumpAndSettle();
    expect(
      h.bank.calls.last.$1,
      const BankFilter(
        grade: Grade.grade7,
        type: ProblemType.fill,
        figures: true,
      ),
    );

    await tester.tap(_chip('无配图'));
    await tester.pumpAndSettle();
    expect(h.bank.calls.last.$1.figures, isFalse);

    await tester.tap(_chip('七年级')); // 再点一次：不限年级
    await tester.pumpAndSettle();
    expect(h.bank.calls.last.$1.grade, isNull);

    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(h.bank.calls.last.$1, const BankFilter());
    expect(find.text('清除筛选'), findsNothing);
  });

  testWidgets('搜索：输入题号或关键词，按回车或点搜索按钮生效', (tester) async {
    final h = await _open(tester);

    await tester.enterText(find.byType(EditableText), ' cmm-2 ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(h.bank.calls.last.$1.text, 'cmm-2');

    await tester.enterText(find.byType(EditableText), '三角形');
    await tester.tap(find.byIcon(AppIcons.search));
    await tester.pumpAndSettle();
    expect(h.bank.calls.last.$1.text, '三角形');

    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      isEmpty,
    );
  });

  testWidgets('题多时分页：点"再加载"接着取下一页，加载完按钮就没有了', (tester) async {
    final h = await _open(tester, bank: _FakeBank(total: 35));
    expect(find.text('共 35 道，已显示 30 道'), findsOneWidget);

    final more = find.text('再加载 30 道');
    await tester.scrollUntilVisible(
      more,
      400,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.tap(more);
    await tester.pumpAndSettle();

    expect(h.bank.calls.last, (const BankFilter(), 30, 30));
    expect(find.text('共 35 道，已显示 35 道'), findsOneWidget);
    expect(find.text('再加载 30 道'), findsNothing);
  });

  testWidgets('没有符合条件的题：提示，不是空白', (tester) async {
    await _open(tester, bank: _FakeBank(total: 0));
    expect(find.text('没有符合条件的题'), findsOneWidget);
  });

  testWidgets('点一道题：像拍题识别出来一样开始讲题，进讲题页', (tester) async {
    final h = await _open(tester);

    await tester.tap(find.text('第 2 题的题干文字'));
    await tester.pumpAndSettle();

    expect(h.sessions.created.single.id, 'cmm-2');
    // 题库浏览不给答案，开讲时网关按题号找题库条目；这里发出去的也不带答案
    expect(h.sessions.created.single.bankHit, isTrue);
    expect(find.text('讲题页 sess-1'), findsOneWidget);
    expect(
      h.router.routeInformationProvider.value.uri.path,
      AppRoutes.tutor('sess-1'),
    );
  });

  testWidgets('随机一道：在当前条件里按总数取一个位置，直接开始讲题', (tester) async {
    final h = await _open(
      tester,
      bank: _FakeBank(total: 35),
      random: (n) {
        expect(n, 35);
        return 33;
      },
    );
    await tester.tap(find.byIcon(AppIcons.shuffle));
    await tester.pumpAndSettle();

    expect(h.bank.calls.last, (const BankFilter(), 33, 1));
    expect(h.sessions.created.single.id, 'cmm-34');
    expect(find.text('讲题页 sess-1'), findsOneWidget);
  });

  testWidgets('网关是正式环境、不开放题库浏览（404）：说明原因，不当成出错', (tester) async {
    await _open(
      tester,
      bank: _FakeBank(
        error: const ServerException(
          'HTTP 404',
          statusCode: 404,
          code: 'not_found',
        ),
      ),
    );
    expect(find.text('这个网关没有开放题库浏览（正式环境不开放）'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });

  testWidgets('断网：显示错误和"重试"，重试后恢复', (tester) async {
    var online = false;
    final bank = _FlakyBank(() => online);
    await _open(tester, bank: bank);
    expect(find.text('重试'), findsOneWidget);

    online = true;
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.text('第 1 题的题干文字'), findsOneWidget);
  });
}

/// 先断网、后恢复。
class _FlakyBank extends _FakeBank {
  _FlakyBank(this.online);

  final bool Function() online;

  @override
  Future<BankPage> browse(
    BankFilter filter, {
    int offset = 0,
    required int limit,
  }) async {
    if (!online()) throw const NetworkException('offline');
    return super.browse(filter, offset: offset, limit: limit);
  }
}
