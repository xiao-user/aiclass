import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 复习里的"讲题时发现的误解"（review.md「讲题时发现的误解」）：揭开答案以后才显示，
/// 在答案卡下面单独一张白底卡片，带"AI 生成"标识；没有这句话的题和原来一样。
void main() {
  const diagnosis = '把八折用在了进价上';
  const label = '讲题时发现的误解';

  /// 两道今天到期的错题：先到期的先复习，所以第 1 题带这句话，第 2 题没有（老错题）。
  Future<AppHarness> open(WidgetTester tester) async {
    final h = AppHarness(tester);
    await h.start(demoData: false);
    final now = DateTime.now();
    final withDiagnosis = MistakeEntry(
      id: 'discount',
      problem: const Problem(
        id: 'discount',
        stem: '一件衣服标价 100 元，打八折出售，售价是多少元？',
      ),
      source: MistakeSource.tutor,
      knowledgePointIds: const ['m7a-linear-eq-app'],
      diagnosis: diagnosis,
      finalAnswer: '80 元',
      methodPoints: const ['售价 = 标价 × 折扣'],
      createdAt: now,
      review: ReviewState(dueAt: now.subtract(const Duration(hours: 2))),
    );
    final plain = MistakeEntry(
      id: 'calc',
      problem: const Problem(id: 'calc', stem: '计算 3 + 2 × 4 的结果'),
      source: MistakeSource.tutor,
      knowledgePointIds: const ['m7a-rational-ops'],
      finalAnswer: '11',
      createdAt: now,
      review: ReviewState(dueAt: now.subtract(const Duration(hours: 1))),
    );
    await tester.runAsync(() async {
      final repository = h.container.read(mistakeRepositoryProvider);
      await repository.save(withDiagnosis);
      await repository.save(plain);
    });
    h.go(AppRoutes.reviewSession);
    await h.settle(30);
    expect(find.text('第 1 / 2 题'), findsOneWidget);
    return h;
  }

  Future<void> reveal(AppHarness h) async {
    await h.tester.tap(find.text('我做好了，看答案'));
    await h.settle(10);
  }

  Finder cardOf(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(AppCard));
  double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

  testWidgets('带这句话的错题：揭开答案前看不到；揭开后在答案卡下面一张白底卡片，带"AI 生成"标识', (tester) async {
    final h = await open(tester);
    expect(find.text(label), findsNothing);
    expect(find.textContaining('进价上'), findsNothing, reason: '先给就成了提示');
    expect(find.byType(AiBadge), findsNothing);

    await reveal(h);
    expect(find.text(label), findsOneWidget);
    final card = cardOf(label);
    expect(card, findsOneWidget, reason: '单独一张卡片，不套在答案卡里');
    expect(
      tester.widget<AppCard>(card).tone,
      isNull,
      reason: '白底：答案卡的灰底上 AI 标识对比度不够',
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('进价上')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.byType(AiBadge)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('AI 生成')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.textContaining('掌握')),
      findsNothing,
      reason: '只说当时的误解',
    );

    // 位置：答案卡下面、自评上面
    expect(
      top(tester, card),
      greaterThan(tester.getBottomLeft(cardOf('答案')).dy),
    );
    expect(top(tester, card), lessThan(top(tester, find.text('你这次做得怎么样？'))));
    await h.finish();
  });

  testWidgets('没有这句话的错题：揭开前后都和原来一样，上一题的卡片也不会带过来', (tester) async {
    final h = await open(tester);
    await reveal(h);
    expect(find.text(label), findsOneWidget);
    await tester.tap(find.text('做对了'));
    await h.settle(20);
    expect(find.text('第 2 / 2 题'), findsOneWidget);
    expect(find.text(label), findsNothing);
    expect(find.byType(AiBadge), findsNothing);

    await reveal(h);
    expect(find.text('11'), findsOneWidget);
    expect(find.text(label), findsNothing);
    expect(find.byType(AiBadge), findsNothing);
    // 答案卡下面直接是"自评"，间距和原来一样
    expect(
      top(tester, find.text('你这次做得怎么样？')) -
          tester.getBottomLeft(cardOf('答案')).dy,
      AppSpacing.l,
    );
    await h.finish();
  });
}
