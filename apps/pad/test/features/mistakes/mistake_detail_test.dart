import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/mistakes/mistakes.dart';
import 'package:aiclass_pad/features/review/review.dart';
import 'package:aiclass_pad/features/tutor/tutor.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_canvas.dart';
import 'package:aiclass_pad/shared/ink/ink_models.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../design_system/design_harness.dart' show shapeOf;
import '../../support/app_harness.dart';

/// 错题详情里的"讲题时发现的误解"（mistakes.md「讲题时发现的误解」）。
void main() {
  const diagnosis = '把“绝对值最小”当成“数本身最小”';
  const label = '讲题时发现的误解';

  MistakeEntry entryWith({
    String? diagnosis,
    String? focusSkill,
    String? sessionId,
  }) {
    final now = DateTime.now();
    return MistakeEntry(
      id: 'abs-min',
      problem: const Problem(
        id: 'abs-min',
        stem: '绝对值最小的数是（　　）',
        knowledgePointIds: ['m7a-rational'],
      ),
      source: MistakeSource.tutor,
      sessionId: sessionId,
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
    expect(find.text('查看解析'), findsOneWidget);
    expect(find.textContaining('掌握进度'), findsNothing);
    await h.finish();
  });

  testWidgets('错因标签和复习状态标签用语气的淡底，知识点标签保持中性', (tester) async {
    final h = await open(tester, entryWith(diagnosis: diagnosis));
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
      containsAll([AppTone.corrective, AppTone.hint]),
      reason: '错因（纠正）和到期状态（提示）两个标签都要检查到',
    );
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
      find.descendant(of: card(), matching: find.text('针对这个误解练一组')),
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

  // ---------------------------------------------------------------- 当时的草稿

  group('你当时的草稿（mistakes.md「当时的草稿」）', () {
    const title = '你当时的草稿';

    InkStroke stroke(String id, double x2) => InkStroke(
      id: id,
      points: [const InkPoint(100, 100, 0.5), InkPoint(x2, 160, 0.5)],
      color: InkColor.primary,
      width: 3,
    );

    /// 把一份草稿存成某次讲题的草稿纸（和讲题页存的是同一个地方）。
    Future<void> saveDraft(
      AppHarness h,
      String sessionId,
      List<InkStroke> strokes,
    ) => h.tester.runAsync(
      () => h.container
          .read(tutorSessionRepositoryProvider)
          .saveScratch(sessionId, strokes),
    );

    Future<AppHarness> openWith(
      WidgetTester tester, {
      String? sessionId,
      List<InkStroke>? strokes,
    }) async {
      final h = AppHarness(tester);
      await h.start();
      if (sessionId != null && strokes != null) {
        await saveDraft(h, sessionId, strokes);
      }
      await tester.runAsync(
        () => h.container
            .read(mistakeRepositoryProvider)
            .save(entryWith(sessionId: sessionId)),
      );
      h.go(AppRoutes.mistake('abs-min'));
      await h.settle(20);
      return h;
    }

    Future<void> reveal(AppHarness h) async {
      await h.tester.tap(find.text('查看解析'));
      await h.settle(10);
      await h.tester.tap(find.text('查看答案'));
      await h.settle(10);
      await h.tester.tap(find.text('试题解析').first);
      await h.settle(10);
    }

    testWidgets('答案揭开以后，答案卡下面一张"你当时的草稿"：缩略图 + 笔数，不放大', (tester) async {
      final semantics = tester.ensureSemantics();
      final h = await openWith(
        tester,
        sessionId: 's1',
        strokes: [stroke('a', 260), stroke('b', 200)],
      );
      expect(find.text(title), findsNothing, reason: '草稿里可能写着答案：揭开前不给看');
      expect(find.byType(InkThumbnail), findsNothing);

      await reveal(h);
      expect(find.text(title), findsOneWidget);
      expect(find.byType(InkThumbnail), findsOneWidget);
      // 读屏读到标题和"共 N 笔"（笔迹是图，读不出内容）
      expect(find.bySemanticsLabel(RegExp('手写草稿，共 2 笔')), findsOneWidget);
      // 位置：答案卡下面
      expect(
        tester.getTopLeft(find.text(title)).dy,
        greaterThan(tester.getBottomLeft(find.text('参考答案').last).dy),
      );
      // 笔迹 160×60 → 外框 208×108：比卡片窄，按原来的大小
      expect(
        tester.getSize(find.byType(InkThumbnail)),
        const Size(208, 108),
        reason: '不放大',
      );
      semantics.dispose();
      await h.finish();
    });

    testWidgets('没有来源讲题会话（练习里记下的、手动添加的）：没有这张卡', (tester) async {
      final h = await openWith(tester);
      await reveal(h);
      expect(find.text(title), findsNothing);
      expect(find.byType(InkThumbnail), findsNothing);
      await h.finish();
    });

    testWidgets('有会话但没写过草稿（或讲题被删了）：没有这张卡，也不留空位', (tester) async {
      final h = await openWith(tester, sessionId: 's2', strokes: const []);
      await reveal(h);
      expect(find.text(title), findsNothing);
      await h.finish();
    });
  });
}
