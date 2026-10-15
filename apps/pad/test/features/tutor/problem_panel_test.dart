import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/problem_panel.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:aiclass_pad/shared/ink/ink_surface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 题目卡不能把对话区、输入区挤没，也不能被左下角的草稿纸按钮盖住：带配图的长题限制高度，超出的在卡片里滚动。
void main() {
  // 一道很长的题：几百个字 + 四个选项
  final tall = Problem(
    id: 'cmm-258',
    type: ProblemType.choice,
    stem: List.generate(
      30,
      (i) => '第 ${i + 1} 句：为了测量圆形工件的直径，把木块顶在工件两侧。',
    ).join('\n'),
    options: const [
      ProblemOption(key: 'a', text: '甲对乙不对'),
      ProblemOption(key: 'b', text: '甲不对乙对'),
      ProblemOption(key: 'c', text: '两人都不对'),
      ProblemOption(key: 'd', text: '两人都对'),
    ],
  );

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(1180, 820),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => AppDesignScope(child: c!),
          home: child,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('给了高度上限：卡片不超过上限，内容在里面滚动，标题还在上面', (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 480,
          child: ProblemCard(problem: tall, maxHeight: 300),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ProblemCard)).height,
      lessThanOrEqualTo(300),
    );
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('题目'), findsOneWidget);
  });

  testWidgets('短题没有上限也不滚动：卡片就是内容那么高', (tester) async {
    await pump(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 480,
          child: ProblemCard(
            problem: Problem(id: 'p', stem: r'计算 $1+1$'),
          ),
        ),
      ),
    );
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.getSize(find.byType(ProblemCard)).height, lessThan(200));
  });

  testWidgets('横屏左栏：长题的卡片最高到左栏扣掉草稿纸按钮的位置，超出的在卡片里滚动', (tester) async {
    await pump(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 531,
          height: 820,
          child: ProblemPanel(problem: tall),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final card = tester.getRect(find.byType(ProblemCard));
    expect(card.top, 0, reason: '统一边距由页面工作区提供，纸面内不再套一层外边距');
    expect(
      card.bottom,
      closeTo(820 - AppSizes.fabClearance, 1),
      reason: '长题把卡片撑到上限：下面留给悬浮按钮',
    );
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.text('题目'), findsOneWidget);
  });

  testWidgets('横屏左栏：短题就是内容那么高，下面是空的（草稿纸不再常驻）', (tester) async {
    await pump(
      tester,
      const Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 531,
          height: 820,
          child: ProblemPanel(
            problem: Problem(id: 'p', stem: r'计算 $1+1$'),
          ),
        ),
      ),
    );
    final card = tester.getRect(find.byType(ProblemCard));
    expect(card.top, 0, reason: '统一边距由页面工作区提供，纸面内不再套一层外边距');
    expect(card.height, lessThan(200));
    expect(find.byType(InkSurface), findsNothing, reason: '草稿纸在悬浮层里，左栏本身不画它');
  });
}
