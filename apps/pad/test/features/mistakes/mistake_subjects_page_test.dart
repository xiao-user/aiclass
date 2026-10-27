import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/mistakes/presentation/mistake_book_page.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

void main() {
  /// 往物理科目里加 [count] 道错题（沿用示例错题的复习进度：今天到期、已有答案）。
  Future<void> addPhysics(
    AppHarness h,
    WidgetTester tester,
    int count, {
    DateTime? dueAt,
  }) async {
    final original = h.container.read(allMistakesProvider).value!.first;
    await tester.runAsync(() async {
      for (var i = 0; i < count; i++) {
        await h.container
            .read(mistakeRepositoryProvider)
            .save(
              original.copyWith(
                id: 'physics-$i',
                problem: original.problem.copyWith(
                  id: 'physics-question-$i',
                  subject: Subject.physics,
                  stem: '测量小灯泡的电阻 $i',
                ),
                knowledgePointIds: [],
                review: dueAt == null
                    ? original.review
                    : original.review.copyWith(dueAt: dueAt),
              ),
            );
      }
    });
  }

  Finder subject(Subject value) =>
      find.byKey(ValueKey('shelf-book-${value.name}'));
  String? position(WidgetTester tester) => tester
      .widget<Semantics>(find.byKey(const ValueKey('book-shelf-navigation')))
      .properties
      .value;

  testWidgets('科目目录用真实题数，选科后仅显示该科，返回保留目录', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    final original = h.container.read(allMistakesProvider).value!.first;
    await tester.runAsync(
      () => h.container
          .read(mistakeRepositoryProvider)
          .save(
            original.copyWith(
              id: 'physics-entry',
              problem: original.problem.copyWith(
                id: 'physics-question',
                subject: Subject.physics,
                stem: '测量小灯泡的电阻',
              ),
              knowledgePointIds: [],
            ),
          ),
    );
    h.go(AppRoutes.mistakeSubjects);
    await h.settle(20);
    Finder subject(Subject value) =>
        find.byKey(ValueKey('shelf-book-${value.name}'));
    expect(
      find.descendant(of: subject(Subject.math), matching: find.text('3 道错题')),
      findsOneWidget,
    );
    expect(
      tester.getCenter(subject(Subject.math)).dy,
      closeTo(
        tester.getSize(find.byType(AppScaffold)).height / 2 -
            AppBookMetrics.lift,
        1,
      ),
      reason: '书列补偿标题栏高度后相对全页居中',
    );
    expect(find.text('左右滑动选择科目，点书本查看错题'), findsNothing);
    expect(find.text('错题本'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(AppBookShelf),
        matching: find.byType(AppIconButton),
      ),
      findsNothing,
    );
    final pages = tester
        .widget<PageView>(find.byKey(const ValueKey('book-shelf-pages')))
        .controller!;
    pages.jumpToPage(3);
    await h.settle(12);
    expect(
      find.descendant(
        of: subject(Subject.physics),
        matching: find.text('1 道错题'),
      ),
      findsOneWidget,
    );
    expect(find.text('对话收藏'), findsNothing);
    await tester.tap(subject(Subject.physics));
    await h.settle(20);
    expect(
      tester.widget<MistakeBookPage>(find.byType(MistakeBookPage)).subject,
      Subject.physics,
    );
    expect(find.byType(MistakeListTile), findsOneWidget);
    expect(
      tester.getCenter(find.byType(MistakeListTile)).dx,
      tester.getSize(find.byType(MistakeBookPage)).width / 2,
    );
    expect(find.text('全部 1'), findsOneWidget);
    await tester.tap(find.byType(MistakeListTile));
    await h.settle(20);
    expect(h.location, AppRoutes.mistake('physics-entry'));
    h.container.read(appRouterProvider).pop();
    await h.settle(20);
    await tester.tap(find.text('知识分类'));
    await h.settle(20);
    expect(find.text('未分类'), findsOneWidget);
    expect(find.byType(MistakeListTile), findsOneWidget);
    expect(
      tester.getCenter(find.byType(MistakeListTile)).dx,
      tester.getSize(find.byType(MistakeBookPage)).width / 2,
    );
    h.container.read(appRouterProvider).pop();
    await h.settle(20);
    expect(h.location, AppRoutes.mistakeSubjects);
    await tester.tap(subject(Subject.english));
    await tester.pumpAndSettle();
    expect(h.location, AppRoutes.mistakeSubjects);
    await tester.tap(subject(Subject.english));
    await h.settle(20);
    expect(find.text('这个科目还没有错题'), findsOneWidget);
    expect(find.textContaining('到了复习时间'), findsNothing);
    expect(find.byType(MistakeListTile), findsNothing);
    await h.finish();
  });

  testWidgets('有到期的科目封面多一行「N 道待复习」，没到期的不显示', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    // 物理 1 道、明年才到期
    await addPhysics(h, tester, 1, dueAt: DateTime(2099));
    h.go(AppRoutes.mistakeSubjects);
    await h.settle(20);
    expect(
      find.descendant(of: subject(Subject.math), matching: find.text('3 道错题')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: subject(Subject.math), matching: find.text('2 道待复习')),
      findsOneWidget,
      reason: '示例数据里数学 3 道、2 道今天到期',
    );
    final pages = tester
        .widget<PageView>(find.byKey(const ValueKey('book-shelf-pages')))
        .controller!;
    pages.jumpToPage(3);
    await h.settle(12);
    expect(
      find.descendant(
        of: subject(Subject.physics),
        matching: find.text('1 道错题'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: subject(Subject.physics),
        matching: find.textContaining('待复习'),
      ),
      findsNothing,
      reason: '物理的这道明年才到期',
    );
    // 读屏的标签带上它
    final semantics = tester.ensureSemantics();
    pages.jumpToPage(0);
    await h.settle(12);
    expect(find.bySemanticsLabel('数学，3 道错题，2 道待复习'), findsOneWidget);
    // 没在中间的书：读屏要先说一声"点一下只是移到中间"
    expect(
      tester.getSemantics(find.bySemanticsLabel('语文，0 道错题')).hint,
      '点一下移到中间，再点一下进入',
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('数学，3 道错题，2 道待复习')).hint,
      isEmpty,
    );
    semantics.dispose();
    await h.finish();
  });

  testWidgets('第一次停在待复习最多的科目；打开过某科后再进来，停在那一科', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    // 物理 3 道都到期，比数学的 2 道多
    await addPhysics(h, tester, 3);
    h.go(AppRoutes.mistakeSubjects);
    await h.settle(20);
    expect(position(tester), '4 / 5');
    expect(tester.getCenter(subject(Subject.physics)).dx, closeTo(590, 1));

    // 点英语（物理左边那本）：先移到中间，再点一下进入
    await tester.tap(subject(Subject.english));
    await tester.pumpAndSettle();
    await tester.tap(subject(Subject.english));
    await h.settle(20);
    expect(
      tester.widget<MistakeBookPage>(find.byType(MistakeBookPage)).subject,
      Subject.english,
    );
    // 回到目录：书停在英语；再退到错题本枢纽页、重新进入目录：仍然停在英语
    h.container.read(appRouterProvider).pop();
    await h.settle(20);
    expect(position(tester), '3 / 5');
    h.container.read(appRouterProvider).pop();
    await h.settle(20);
    h.go(AppRoutes.mistakeSubjects);
    await h.settle(20);
    expect(position(tester), '3 / 5');
    expect(tester.getCenter(subject(Subject.english)).dx, closeTo(590, 1));
    await h.finish();
  });

  testWidgets('科目内重置仅清筛选，不会混入其他科目', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.mistakesForSubject('english'));
    await h.settle(20);
    await tester.tap(find.widgetWithText(AppChip, '已掌握 0'));
    await h.settle(10);
    await tester.tap(find.widgetWithText(AppButton, '清除筛选'));
    await h.settle(10);
    expect(
      tester.widget<MistakeBookPage>(find.byType(MistakeBookPage)).subject,
      Subject.english,
    );
    expect(find.byType(MistakeListTile), findsNothing);
    expect(find.text('全部 0'), findsOneWidget);
    await h.finish();
  });
}
