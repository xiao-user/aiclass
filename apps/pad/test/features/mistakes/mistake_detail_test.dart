import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 错题详情里的"讲题时发现的误解"（mistakes.md「讲题时发现的误解」）。
void main() {
  const diagnosis = '把“绝对值最小”当成“数本身最小”';
  const label = '讲题时发现的误解';

  MistakeEntry entryWith({String? diagnosis, String? focusSkill}) {
    final now = DateTime.now();
    return MistakeEntry(
      id: 'abs-min',
      problem: const Problem(
        id: 'abs-min',
        stem: '绝对值最小的数是（　　）',
        knowledgePointIds: ['m7a-rational'],
      ),
      source: MistakeSource.tutor,
      knowledgePointIds: const ['m7a-rational'],
      errorCause: ErrorCause.concept,
      diagnosis: diagnosis,
      focusSkill: focusSkill,
      finalAnswer: 'C',
      createdAt: now,
      review: ReviewState(dueAt: now),
    );
  }

  Future<AppHarness> open(WidgetTester tester, MistakeEntry entry) async {
    final h = AppHarness(tester);
    await h.start();
    await tester.runAsync(
      () => h.container.read(mistakeRepositoryProvider).save(entry),
    );
    h.go(AppRoutes.mistake(entry.id));
    await h.settle(20);
    return h;
  }

  Finder card() =>
      find.ancestor(of: find.text(label), matching: find.byType(AppCard));

  testWidgets('错因下面一张卡片：这句话 + "AI 生成"标识，不说已掌握', (tester) async {
    final h = await open(tester, entryWith(diagnosis: diagnosis));
    expect(find.text(label), findsOneWidget);
    expect(
      find.descendant(of: card(), matching: find.textContaining('绝对值最小')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card(), matching: find.byType(AiBadge)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card(), matching: find.text('AI 生成')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card(), matching: find.textContaining('掌握')),
      findsNothing,
    );

    // 位置：错因标签之后、掌握进度之前
    double top(Finder f) => tester.getTopLeft(f).dy;
    expect(top(find.text(label)), greaterThan(top(find.text('概念不清'))));
    expect(top(find.text(label)), lessThan(top(find.text('掌握进度'))));
    await h.finish();
  });

  testWidgets('学生改了错因：错因按学生选的显示，这句话不变', (tester) async {
    final h = await open(tester, entryWith(diagnosis: diagnosis));
    await tester.tap(find.text('概念不清'));
    await h.settle(10);
    await tester.tap(find.text('计算失误').last);
    await h.settle(10);

    expect(find.text('计算失误'), findsOneWidget);
    expect(find.text('概念不清'), findsNothing);
    expect(find.text(label), findsOneWidget);
    final saved = await tester.runAsync(
      () => h.container.read(mistakeRepositoryProvider).getById('abs-min'),
    );
    expect(saved!.errorCause, ErrorCause.calculation);
    expect(saved.diagnosis, diagnosis);
    await h.finish();
  });

  testWidgets('选出了细则：误解卡下面能直接练一组针对它的题', (tester) async {
    final h = await open(
      tester,
      entryWith(
        diagnosis: diagnosis,
        focusSkill: 'm7a-rational.absolute-value',
      ),
    );
    expect(
      find.descendant(
        of: card(),
        matching: find.text('针对这个误解练一组'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('针对这个误解练一组'));
    await h.settle(30);
    expect(h.location, AppRoutes.practiceSession);
    await h.finish();
  });

  testWidgets('没有细则（收尾没选出来）：误解卡照旧，没有这个按钮', (tester) async {
    final h = await open(tester, entryWith(diagnosis: diagnosis));
    expect(find.text('针对这个误解练一组'), findsNothing);
    await h.finish();
  });

  testWidgets('没有这句话（老错题、没确认误解）：和原来一样，没有这张卡片', (tester) async {
    final h = await open(tester, entryWith());
    expect(find.text('概念不清'), findsOneWidget);
    expect(find.text(label), findsNothing);
    expect(find.byType(AiBadge), findsNothing);
    await h.finish();
  });
}
