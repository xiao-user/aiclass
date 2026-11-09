import 'dart:async';

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_repositories.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_session.dart';
import 'package:aiclass_pad/features/tutor/presentation/tutor_controller.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/dialogue_view.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/problem_panel.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

class _ControlledTutor implements TutorRepository {
  @override
  Stream<TutorEvent> explainProblem({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => sendInput(
    sessionId: sessionId,
    input: const StudentInput.command(command: TutorCommand.showExplanation),
  );

  final inputs = <StudentInput>[];
  final cancelled = <String>[];
  final events = StreamController<TutorEvent>.broadcast();

  @override
  Stream<TutorEvent> startSession({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
  }) => events.stream;

  @override
  Stream<TutorEvent> sendInput({
    required String sessionId,
    required StudentInput input,
    String? eventId,
  }) {
    inputs.add(input);
    return events.stream;
  }

  @override
  Future<void> restore({
    required String sessionId,
    required Problem problem,
    required TutorContext context,
    required List<StudentInput> history,
    List<TutorConversationMessage> conversation = const [],
  }) async {}

  @override
  Future<void> cancel(String sessionId) async {
    cancelled.add(sessionId);
  }

  @override
  Future<void> prepare({
    required Problem problem,
    required Grade grade,
    TutorContext? context,
  }) async {}
}

void main() {
  for (final size in [
    const Size(1180, 820),
    const Size(834, 1194),
    const Size(390, 844),
  ]) {
    testWidgets('真实带练 $size：AI 互动与变式共用原动作区域，数字输入不生成新面板', (tester) async {
      final tutor = _ControlledTutor();
      final h = AppHarness(tester);
      await h.start(
        size: size,
        overrides: [tutorRepositoryProvider.overrideWithValue(tutor)],
      );
      if (size.width < 600) {
        await tester.runAsync(
          () => h.container
              .read(preferencesProvider.notifier)
              .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
        );
      }
      final repository = h.container.read(tutorSessionRepositoryProvider);
      final session = await tester.runAsync(() async {
        final created = await repository.create(
          const Problem(id: 'tutor-ui', stem: '计算 1+1'),
        );
        final waiting = created.copyWith(
          turns: const [
            TutorTurn(
              id: 'question',
              role: TurnRole.tutor,
              blocks: [
                TutorBlock.question(id: 'q', markdown: '先想一想，1+1 等于多少？'),
              ],
            ),
            TutorTurn(
              id: 'hint',
              role: TurnRole.tutor,
              blocks: [
                TutorBlock.hint(id: 'h', level: 1, markdown: '可以试着数一数。'),
              ],
            ),
          ],
          awaiting: const AwaitingInput(
            kind: AwaitingKind.choice,
            choices: [
              InputChoice(key: 'a', text: '1'),
              InputChoice(key: 'b', text: '2'),
              InputChoice(key: 'c', text: '3'),
              InputChoice(key: 'd', text: '4'),
            ],
          ),
        );
        await repository.save(waiting);
        return waiting;
      });
      h.go(AppRoutes.tutor(session!.id));
      await h.settle(24);
      expect(
        tester
            .widget<AppStudyLayout>(find.byType(AppStudyLayout))
            .backgroundColor,
        AppPalette.brand,
      );
      final workspace = find.descendant(
        of: find.byType(AppStudyLayout),
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is ShapeDecoration &&
              (w.decoration as ShapeDecoration).shape == AppShapes.panel,
        ),
      );
      expect(workspace, findsOneWidget);
      final paper = tester.getRect(workspace);
      expect(paper.left, AppSpacing.l);
      expect(size.width - paper.right, AppSpacing.l);
      final dock = tester.getRect(find.byType(AppTutorResponseDock));
      expect(dock.left, AppSpacing.l);
      expect(dock.right, size.width - AppSpacing.l);
      expect(dock.bottom, size.height - AppSpacing.l);
      expect(paper.bottom, size.height - AppSpacing.l);
      expect(dock.top, lessThan(paper.bottom), reason: '浮块覆盖页面，不能把主工作区挤成上下分屏');
      final back = find.byWidgetPredicate(
        (w) => w is AppStudyHeaderButton && w.label == '返回',
      );
      expect(tester.getRect(back).bottom, lessThan(paper.top));
      final progress = tester.widget<SegmentedProgress>(
        find.byType(SegmentedProgress),
      );
      expect(progress.trackColor, AppStudyColors.pending);
      expect(progress.currentColor, AppStudyColors.current);
      expect(progress.successColor, HubPalette.onHub);
      final question = tester.getRect(
        find.byType(
          size.width >= AppBreakpoints.expanded ? ProblemPanel : ProblemCard,
        ),
      );
      expect(question.left - paper.left, AppSpacing.l);
      expect(question.top - paper.top, AppSpacing.l);
      if (size.width >= AppBreakpoints.expanded) {
        final dialogue = tester.getRect(find.byType(DialogueView));
        expect(dialogue.left - question.right, AppSpacing.l);
        expect(paper.right - dialogue.right, AppSpacing.l);
        expect(paper.bottom - question.bottom, AppSpacing.l);
        expect(question.width / dialogue.width, closeTo(4 / 5, 0.001));
      }
      final panel = find.byType(AppTutorResponsePanel);
      expect(
        tester.getSize(panel).height,
        lessThanOrEqualTo(size.height * AppSizes.tutorDockDefaultShare),
        reason: '默认内容高度有上限，窄窗不遮掉问题',
      );
      final field = find.byType(AppTextField);
      expect(find.byType(AiBadge), findsNothing);
      expect(find.text('内容由AI生成'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DialogueView),
          matching: find.byType(AppCard),
        ),
        findsNothing,
        reason: '保留内容块自身样式，不再套一层 AI 回复卡片',
      );
      expect(panel, findsOneWidget);
      expect(
        tester.getSize(find.byType(DialogueView)).height,
        greaterThan(AppSizes.fabClearance),
        reason: '作答面板不能挤掉对话区或让草稿纸覆盖题目',
      );
      expect(
        find.descendant(
          of: panel,
          matching: find.byWidgetPredicate(
            (w) => w is MathText && w.source == '先想一想，1+1 等于多少？',
          ),
        ),
        findsNothing,
        reason: '问题继续在对话里显示，不复制到动作区域',
      );
      final hint = find.byWidgetPredicate(
        (w) => w is AppTutorQuickAction && w.emphasis,
      );
      expect(tester.widget<AppTutorResponsePanel>(panel).floating, isTrue);
      final beforePanelSize = tester.getRect(workspace);
      final panelHandle = find.bySemanticsLabel('拖动调整答题面板高度');
      await tester.tap(panelHandle);
      await h.settle(6);
      expect(tester.getSize(panel).height, AppSizes.minTouchTarget);
      expect(
        tester.getRect(workspace),
        beforePanelSize,
        reason: '收起浮块不改变主面板尺寸',
      );
      expect(
        tester.getRect(field).center.dy,
        lessThan(tester.getRect(panel).top),
        reason: '收起后可以手动输入',
      );
      await tester.tap(panelHandle);
      await h.settle(6);
      expect(tester.getRect(hint).bottom, lessThan(tester.getRect(field).top));
      final keyboard = find.byWidgetPredicate(
        (w) => w is AppTutorComposerButton && !w.primary,
      );
      final send = find.byWidgetPredicate(
        (w) => w is AppTutorComposerButton && w.primary,
      );
      expect(find.byIcon(AppIcons.send), findsOneWidget);
      expect(
        tester.getRect(find.byType(AppTutorAttribution)).top,
        greaterThan(tester.getRect(field).bottom),
      );
      final attribution = tester.widget<Text>(find.text('内容由AI生成'));
      expect(attribution.style?.fontSize, AppFontSizes.tutorAttribution);
      expect(attribution.style?.height, 1);
      expect(
        attribution.style?.color,
        AppTheme.light().colorScheme.onSurfaceVariant,
      );
      expect(
        tester.getRect(keyboard).right,
        lessThan(tester.getRect(field).left),
      );
      expect(
        tester.getRect(send).left,
        greaterThan(tester.getRect(field).right),
      );
      if (size.width < AppBreakpoints.medium) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 350);
        await h.settle(6);
        expect(tester.takeException(), isNull, reason: '手动输入时保留题目与输入空间');
        expect(
          find.byKey(const ValueKey('circle-ask-entry')),
          findsNothing,
          reason: '键盘打开时圈选入口不能挡住发送按钮',
        );
        expect(panel, findsNothing, reason: '软键盘展开时临时收起选项，awaiting 保持');
        tester.view.resetViewInsets();
        await h.settle(6);
        expect(find.byKey(const ValueKey('circle-ask-entry')), findsOneWidget);
        expect(panel, findsOneWidget, reason: '收起键盘后恢复同一轮互动选项');
      }
      final handle = find.bySemanticsLabel('拖动调整答题面板高度');
      final initialHeight = tester.getSize(panel).height;
      await tester.drag(handle, const Offset(0, -1000));
      await h.settle(6);
      expect(tester.getSize(panel).height, greaterThanOrEqualTo(initialHeight));
      expect(
        tester.getSize(panel).height,
        lessThanOrEqualTo(size.height * AppSizes.tutorDockMaxShare),
      );
      expect(tester.takeException(), isNull, reason: '拖到上限仍保留原题、对话与输入空间');
      await tester.drag(handle, const Offset(0, 1000));
      await h.settle(6);
      expect(tester.getSize(panel).height, lessThanOrEqualTo(initialHeight));
      expect(
        tester.getRect(workspace),
        beforePanelSize,
        reason: '拖拽仅改变浮块，不压缩原题页面',
      );
      expect(tester.takeException(), isNull);
      await tester.tap(handle);
      await h.settle(6);
      await tester.ensureVisible(find.widgetWithText(AppOptionTile, 'B'));
      await h.settle(6);
      await tester.tap(find.widgetWithText(AppOptionTile, 'B'));
      await h.settle(6);
      expect(tutor.inputs.single, const StudentInput.choice(key: 'b'));
      final sentSession = h.container
          .read(tutorControllerProvider(session.id))
          .session!;
      expect(
        sentSession.turns
            .lastWhere((t) => t.role == TurnRole.student)
            .displayText,
        'B. 2',
      );
      expect(panel, findsNothing, reason: '回复期间收起上一轮作答模块');
      expect(find.byIcon(AppIcons.send), findsNothing);
      expect(find.byIcon(AppIcons.pause), findsOneWidget);
      expect(find.byIcon(AppIcons.stop), findsNothing, reason: '顶部不重复显示停止入口');
      await tester.enterText(find.byType(EditableText), '我先自己算');
      await tester.tap(send);
      await h.settle(6);
      expect(tutor.cancelled.last, session.id);
      expect(tutor.inputs, [const StudentInput.choice(key: 'b')]);
      expect(tester.widget<AppTextField>(field).controller?.text, '我先自己算');
      expect(find.byIcon(AppIcons.send), findsOneWidget);
      expect(find.text('内容由AI生成'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('拖动调整答题面板高度'));
      await h.settle(6);
      await tester.tap(send);
      await h.settle(6);
      expect(tutor.inputs.last, const StudentInput.text(text: '我先自己算'));

      tutor.events
        ..add(const TutorEvent.turnStarted(turnId: 'variant-turn'))
        ..add(
          const TutorEvent.blockCompleted(
            turnId: 'variant-turn',
            block: TutorBlock.variant(
              id: 'variant-block',
              problem: Problem(id: 'variant-problem', stem: '计算 2+2'),
            ),
          ),
        )
        ..add(
          const TutorEvent.turnCompleted(
            turnId: 'variant-turn',
            phase: TutorPhase.variant,
            awaiting: AwaitingInput(
              kind: AwaitingKind.choice,
              choices: [
                InputChoice(key: 'a', text: '再试一次'),
                InputChoice(key: 'b', text: '先说思路'),
              ],
            ),
            hint: HintState(),
          ),
        );
      await h.settle(20);
      expect(find.text('同类题'), findsOneWidget);
      expect(panel, findsOneWidget, reason: '按 AI 下发的互动内容，变式阶段也沿用原区域');
      expect(find.text('√'), findsNothing, reason: '不恢复已移除的数学符号快捷栏');
      await tester.ensureVisible(find.widgetWithText(AppOptionTile, 'B'));
      await h.settle(6);
      await tester.tap(find.widgetWithText(AppOptionTile, 'B'));
      await h.settle(6);
      expect(tutor.inputs.last, const StudentInput.choice(key: 'b'));
      tutor.events
        ..add(const TutorEvent.turnStarted(turnId: 'number-turn'))
        ..add(
          const TutorEvent.turnCompleted(
            turnId: 'number-turn',
            phase: TutorPhase.variant,
            awaiting: AwaitingInput(kind: AwaitingKind.number, unit: '元'),
            hint: HintState(),
          ),
        );
      await h.settle(20);
      expect(panel, findsNothing, reason: '数字输入只更新常驻输入框');
      expect(find.text('√'), findsNothing);
      expect(find.text('元'), findsOneWidget);
      if (size.width < AppBreakpoints.medium) {
        tester.view.viewInsets = const FakeViewPadding(bottom: 350);
        await h.settle(6);
        expect(tester.takeException(), isNull, reason: '大字号窄窗弹出键盘后仍可输入');
      }
      await tester.enterText(find.byType(EditableText), '3/4');
      await h.settle(4);
      await tester.tap(send);
      await h.settle(6);
      expect(tutor.inputs.last, const StudentInput.number(value: '3/4'));
      tester.view.resetViewInsets();
      await h.settle(6);
      await tester.tap(find.byIcon(AppIcons.pause));
      await h.settle(4);
      await tester.enterText(find.byType(EditableText), '我想再试试');
      await tester.tap(send);
      await h.settle(6);
      expect(tutor.inputs.last, const StudentInput.text(text: '我想再试试'));
      expect(tester.takeException(), isNull);
      await h.finish();
      await tutor.events.close();
    });
  }
}
