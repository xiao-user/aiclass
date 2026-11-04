import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/practice/domain/practice_models.dart';
import 'package:aiclass_pad/features/practice/presentation/widgets/hint_cards.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/block_views.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/design_harness.dart' show shapeOf;

/// 讲解里 AI 输出按类型分的块（提问 / 提示 / 反馈 / 方法总结 / 变式题 / 下一步，以及练习里的提示卡）
/// 用语气的淡底（docs/product/03-design-system.md 第 2.1 节「淡底」）：
/// 比普通底色再淡一档，类型靠图标和标题说清。
void main() {
  /// (块, 语气, 画底色的组件)
  final cases = <String, (TutorBlock, AppTone, Type)>{
    '提问': (
      const TutorBlock.question(id: 'q', markdown: '先做什么？'),
      AppTone.brand,
      AppCallout,
    ),
    '提示': (
      const TutorBlock.hint(id: 'h', level: 1, markdown: '想想单位'),
      AppTone.hint,
      AppCallout,
    ),
    '反馈·对': (
      const TutorBlock.feedback(
        id: 'f1',
        tone: FeedbackTone.positive,
        markdown: '对了',
      ),
      AppTone.success,
      AppCallout,
    ),
    '反馈·还差一点': (
      const TutorBlock.feedback(
        id: 'f2',
        tone: FeedbackTone.corrective,
        markdown: '移项要变号',
      ),
      AppTone.corrective,
      AppCallout,
    ),
    '方法总结': (
      const TutorBlock.summary(id: 's', title: '方法', points: ['移项要变号']),
      AppTone.summary,
      AppCard,
    ),
    '变式题': (
      const TutorBlock.variant(
        id: 'v',
        problem: Problem(id: 'v1', stem: '再做一道'),
      ),
      AppTone.brand,
      AppCallout,
    ),
    '下一步': (
      const TutorBlock.nextStep(id: 'n', action: NextStepAction.startTutor),
      AppTone.brand,
      AppCallout,
    ),
  };

  Future<ThemeData> pump(
    WidgetTester tester,
    Widget child,
    Brightness brightness,
  ) async {
    tester.view
      ..physicalSize = const Size(800, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final theme = brightness == Brightness.dark
        ? AppTheme.dark()
        : AppTheme.light();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme,
          locale: const Locale('zh', 'CN'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: [
            AppLocalizations.delegate,
            ...AppDesignScope.localizationsDelegates,
          ],
          builder: (context, c) => AppDesignScope(child: c!),
          home: Scaffold(
            body: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return theme;
  }

  AppToneColors toneOf(ThemeData theme, AppTone tone) => AppToneColors.resolve(
    tone,
    theme.colorScheme,
    theme.extension<AppColors>()!,
  );

  for (final brightness in Brightness.values) {
    for (final entry in cases.entries) {
      testWidgets('讲解里的「${entry.key}」块：语气的淡底（${brightness.name}）', (
        tester,
      ) async {
        final (block, tone, type) = entry.value;
        final theme = await pump(
          tester,
          TutorBlockView(block: block),
          brightness,
        );
        final expected = toneOf(theme, tone);
        final fill = shapeOf(tester, find.byType(type)).color;
        expect(fill, expected.subtle, reason: '${entry.key} 用淡底');
        expect(fill, isNot(expected.container), reason: '不是普通底色');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('练习里的提示卡：语气的淡底，文字仍是琥珀深色（${brightness.name}）', (tester) async {
      final theme = await pump(
        tester,
        const PracticeHintStack(
          hints: [PracticeHint(level: 1, hint: '先想想单位', ai: false)],
          loading: false,
        ),
        brightness,
      );
      final expected = toneOf(theme, AppTone.hint);
      final fill = shapeOf(tester, find.byType(AppCallout)).color;
      expect(fill, expected.subtle);
      expect(fill, isNot(expected.container));
      expect(
        tester.widget<Icon>(find.byIcon(AppTone.hint.icon)).color,
        expected.onContainer,
      );
    });
  }
}
