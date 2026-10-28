import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 复习里的"你当时的草稿"（review.md「当时的草稿」）：揭开答案以后才显示，
/// 在误解卡（没有就在答案卡）下面；没有草稿的题和原来一样。
void main() {
  const title = '你当时的草稿';

  /// 两道今天到期的错题：先到期的先复习，所以第 1 题有来源讲题会话和草稿，第 2 题没有。
  Future<AppHarness> open(
    WidgetTester tester, {
    String? diagnosis,
    bool withStrokes = true,
  }) async {
    final h = AppHarness(tester);
    await h.start(demoData: false);
    final now = DateTime.now();
    final written = MistakeEntry(
      id: 'discount',
      problem: const Problem(
        id: 'discount',
        stem: '一件衣服标价 100 元，打八折出售，售价是多少元？',
      ),
      source: MistakeSource.tutor,
      sessionId: 'session-1',
      knowledgePointIds: const ['m7a-linear-eq-app'],
      diagnosis: diagnosis,
      finalAnswer: '80 元',
      createdAt: now,
      review: ReviewState(dueAt: now.subtract(const Duration(hours: 2))),
    );
    final plain = MistakeEntry(
      id: 'calc',
      problem: const Problem(id: 'calc', stem: '计算 3 + 2 × 4 的结果'),
      source: MistakeSource.manual,
      knowledgePointIds: const ['m7a-rational-ops'],
      finalAnswer: '11',
      createdAt: now,
      review: ReviewState(dueAt: now.subtract(const Duration(hours: 1))),
    );
    await tester.runAsync(() async {
      if (withStrokes) {
        await h.container.read(tutorSessionRepositoryProvider).saveScratch(
          'session-1',
          [
            const InkStroke(
              id: 'a',
              points: [InkPoint(0, 0, 0.5), InkPoint(200, 60, 0.5)],
              color: InkColor.primary,
              width: 3,
            ),
          ],
        );
      }
      final repository = h.container.read(mistakeRepositoryProvider);
      await repository.save(written);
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

  testWidgets('揭开答案前看不到；揭开后在答案卡下面、自评上面一张卡片，缩略图只读', (tester) async {
    final h = await open(tester);
    expect(find.text(title), findsNothing, reason: '题还没做就看当时的写法，等于先给了提示');
    expect(find.byType(InkThumbnail), findsNothing);

    await reveal(h);
    expect(find.text(title), findsOneWidget);
    expect(find.byType(InkThumbnail), findsOneWidget);
    expect(
      top(tester, find.text(title)),
      greaterThan(tester.getBottomLeft(cardOf('答案')).dy),
    );
    expect(
      top(tester, find.text(title)),
      lessThan(top(tester, find.text('你这次做得怎么样？'))),
    );
    // 只读：点缩略图没有任何反应（还在这一题，没弹窗）
    await tester.tap(find.byType(InkThumbnail));
    await h.settle(6);
    expect(find.text('第 1 / 2 题'), findsOneWidget);
    expect(find.byType(AppDialog), findsNothing);
    await h.finish();
  });

  testWidgets('有误解卡时：草稿卡在误解卡下面', (tester) async {
    final h = await open(tester, diagnosis: '把八折用在了进价上');
    await reveal(h);
    expect(find.text('讲题时发现的误解'), findsOneWidget);
    expect(find.text(title), findsOneWidget);
    expect(
      top(tester, find.text(title)),
      greaterThan(tester.getBottomLeft(cardOf('讲题时发现的误解')).dy),
    );
    await h.finish();
  });

  testWidgets('没有草稿（没写过 / 没有来源会话）：和原来一样，间距也不变，上一题的卡片不会带过来', (tester) async {
    final h = await open(tester, withStrokes: false);
    await reveal(h);
    expect(find.text(title), findsNothing);
    expect(
      top(tester, find.text('你这次做得怎么样？')) -
          tester.getBottomLeft(cardOf('答案')).dy,
      AppSpacing.l,
      reason: '答案卡下面直接是自评，和原来一样',
    );
    await tester.tap(find.text('做对了'));
    await h.settle(20);
    expect(find.text('第 2 / 2 题'), findsOneWidget);
    await reveal(h);
    expect(find.text(title), findsNothing);
    await h.finish();
  });

  testWidgets('第 1 题有草稿、第 2 题没有：下一题揭开后不显示上一题的草稿', (tester) async {
    final h = await open(tester);
    await reveal(h);
    expect(find.text(title), findsOneWidget);
    await tester.tap(find.text('做对了'));
    await h.settle(20);
    expect(find.text('第 2 / 2 题'), findsOneWidget);
    expect(find.text(title), findsNothing);
    await reveal(h);
    expect(find.text('11'), findsOneWidget);
    expect(find.text(title), findsNothing);
    expect(find.byType(InkThumbnail), findsNothing);
    await h.finish();
  });
}
