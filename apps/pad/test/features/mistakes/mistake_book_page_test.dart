import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/mistakes/presentation/mistake_book_controller.dart';
import 'package:aiclass_pad/features/mistakes/presentation/mistake_book_page.dart';
import 'package:aiclass_pad/features/review/presentation/review_session_page.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../design_system/design_harness.dart' show shapeOf;
import '../../helpers.dart';
import '../../support/app_harness.dart';

/// 错题列表（功能区，从错题本枢纽页点进来）：筛选块上的数量、复习提示、列表入场。
/// 示例数据里有 3 道错题，其中 2 道今天到期。
void main() {
  Future<AppHarness> open(WidgetTester tester, {FakeClock? clock}) async {
    final h = AppHarness(tester);
    await h.start(
      overrides: [if (clock != null) clockProvider.overrideWithValue(clock)],
    );
    h.go(AppRoutes.mistakeList);
    await h.settle(30);
    return h;
  }

  Finder statusChip(String text) => find.widgetWithText(AppChip, text);

  testWidgets('筛选块上带数量：全部 3、待复习 2、已掌握 0', (tester) async {
    final h = await open(tester);
    expect(statusChip('全部 3'), findsOneWidget);
    expect(statusChip('待复习 2'), findsOneWidget);
    expect(statusChip('已掌握 0'), findsOneWidget);
    await h.finish();
  });

  testWidgets('卡片上的错因和复习状态标签用语气的淡底，和错题详情一致', (tester) async {
    final h = await open(tester);
    // 示例数据里没有已掌握的错题：把一道标成已掌握，「已掌握」标签也要检查到
    final repository = h.container.read(mistakeRepositoryProvider);
    final first = (await tester.runAsync(repository.getAll))!.first;
    await tester.runAsync(
      () => repository.save(first.copyWith(masteredAt: DateTime.now())),
    );
    await h.settle(20);
    final chips = find.byType(TagChip);
    final tones = <AppTone>{};
    for (var i = 0; i < chips.evaluate().length; i++) {
      final chip = tester.widget<TagChip>(chips.at(i));
      if (chip.tone == AppTone.neutral) continue;
      final tone = tester.element(chips.at(i)).tone(chip.tone);
      expect(chip.subtle, isTrue, reason: chip.label);
      expect(
        shapeOf(tester, chips.at(i)).color,
        tone.subtle,
        reason: chip.label,
      );
      tones.add(chip.tone);
    }
    expect(
      tones,
      containsAll([AppTone.corrective, AppTone.success, AppTone.hint]),
      reason: '错因、已掌握、到期三种带语气的标签都要检查到',
    );
    await h.finish();
  });

  testWidgets('数量按当前的错因筛选来算，点了之后列表里就是这么多', (tester) async {
    final h = await open(tester);
    h.container
        .read(mistakeFilterProvider.notifier)
        .update((f) => f.copyWith(cause: ErrorCause.method));
    await h.settle(10);
    expect(statusChip('全部 2'), findsOneWidget);
    expect(statusChip('待复习 1'), findsOneWidget);

    await tester.tap(statusChip('待复习 1'));
    await h.settle(20);
    expect(h.container.read(filteredMistakesProvider), hasLength(1));
    await h.finish();
  });

  testWidgets('有到期的错题：列表上方有复习提示，点「开始复习」进入复习', (tester) async {
    final h = await open(tester);
    expect(find.text('有 2 道错题到了复习时间'), findsOneWidget);

    await tester.tap(find.widgetWithText(AppButton, '开始复习'));
    await h.settle(30);
    expect(find.byType(ReviewSessionPage), findsOneWidget);
    await h.finish();
  });

  testWidgets('没有到期的错题：不显示复习提示', (tester) async {
    // 时间拨回示例数据都还没到期的时候
    final h = await open(
      tester,
      clock: FakeClock(DateTime.now().subtract(const Duration(days: 10))),
    );
    expect(find.textContaining('到了复习时间'), findsNothing);
    expect(statusChip('待复习 0'), findsOneWidget);
    await h.finish();
  });

  // 页内换科目用 context.replace：go_router 对 replace 复用页面 key——沿用同一个页面状态、
  // 不跑页面转场。这两个用例把"分组方式不丢、页面不重建"钉住，防止以后换成 pushReplacement / go。
  // （下拉菜单在测试里连开两次，Flutter 的语义树会报内部断言——错因菜单同样，和换科目无关，
  // 所以每个用例只开一次科目下拉。）
  testWidgets('页内换科目沿用同一个页面：分组方式不丢，限定科目后不显示全科复习提示', (tester) async {
    final h = await open(tester);
    expect(find.text('有 2 道错题到了复习时间'), findsOneWidget);
    await tester.tap(find.text('知识分类'));
    await h.settle(10);
    bool byKnowledge() => tester
        .widget<AppSegmented<bool>>(find.byType(AppSegmented<bool>))
        .selected;
    expect(byKnowledge(), isTrue);
    final page = tester.state(find.byType(MistakeBookPage));

    await tester.tap(find.widgetWithText(AppChip, '全部科目'));
    await h.settle(10);
    await tester.tap(find.text('数学'));
    await h.settle(20);
    expect(
      tester.widget<MistakeBookPage>(find.byType(MistakeBookPage)).subject,
      Subject.math,
    );
    expect(tester.state(find.byType(MistakeBookPage)), same(page));
    expect(byKnowledge(), isTrue, reason: '分组方式留着');
    expect(statusChip('全部 3'), findsOneWidget);
    expect(find.textContaining('到了复习时间'), findsNothing);
    await h.finish();
  });

  testWidgets('从某个科目切回全部科目：全科复习提示回来', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.mistakesForSubject('physics'));
    await h.settle(30);
    expect(find.text('这个科目还没有错题'), findsOneWidget);
    expect(find.textContaining('到了复习时间'), findsNothing);
    final page = tester.state(find.byType(MistakeBookPage));

    await tester.tap(find.widgetWithText(AppChip, '物理'));
    await h.settle(10);
    await tester.tap(find.text('全部科目'));
    await h.settle(20);
    expect(
      tester.widget<MistakeBookPage>(find.byType(MistakeBookPage)).subject,
      isNull,
    );
    expect(tester.state(find.byType(MistakeBookPage)), same(page));
    expect(find.text('有 2 道错题到了复习时间'), findsOneWidget);
    expect(statusChip('全部 3'), findsOneWidget);
    await h.finish();
  });

  testWidgets('列表卡片错开升起，最后都停在原位', (tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.mistakeList);
    // 刚进来的第一帧：还没开始动
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump(const Duration(milliseconds: 30));
    final first = find.textContaining('某商店');
    expect(first, findsOneWidget);
    double alpha(Finder f) => tester
        .widgetList<Opacity>(
          find.ancestor(of: f, matching: find.byType(Opacity)),
        )
        .map((o) => o.opacity)
        .reduce((a, b) => a < b ? a : b);
    expect(alpha(first), lessThan(1));

    await h.settle(40);
    expect(alpha(first), 1);
    expect(alpha(find.textContaining('已知二次函数')), 1);
    await h.finish();
  });
}
