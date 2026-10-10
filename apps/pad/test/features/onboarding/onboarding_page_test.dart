import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/onboarding/presentation/onboarding_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

/// 首次引导：进度条、每一步的样式和选择的回应（docs/product/features/onboarding.md）。
void main() {
  Future<AppHarness> open(WidgetTester tester, {Size? size}) async {
    final h = AppHarness(tester);
    await h.start(withProfile: false, size: size ?? const Size(1180, 820));
    await h.settle(20);
    expect(find.byType(OnboardingPage), findsOneWidget);
    return h;
  }

  List<SegmentState> segments(WidgetTester tester) =>
      tester.widget<SegmentedProgress>(find.byType(SegmentedProgress)).segments;

  double alphaOf(WidgetTester tester, Finder finder) => tester
      .widgetList<Opacity>(
        find.ancestor(of: finder, matching: find.byType(Opacity)),
      )
      .map((o) => o.opacity)
      .reduce((a, b) => a < b ? a : b);

  testWidgets('顶部是 4 段的进度条：走过的成功色，当前这段、没到的各是各的', (tester) async {
    final h = await open(tester);
    expect(segments(tester), [
      SegmentState.current,
      SegmentState.pending,
      SegmentState.pending,
      SegmentState.pending,
    ]);

    await tester.tap(find.text('开始'));
    await h.settle(30);
    expect(segments(tester), [
      SegmentState.success,
      SegmentState.current,
      SegmentState.pending,
      SegmentState.pending,
    ]);
    await h.finish();
  });

  testWidgets('读屏读"第 1 步，共 4 步"', (tester) async {
    final handle = tester.ensureSemantics();
    final h = await open(tester);
    expect(find.bySemanticsLabel('第 1 步，共 4 步'), findsOneWidget);
    handle.dispose();
    await h.finish();
  });

  testWidgets('欢迎页：图标、标题、说明都已经到位', (tester) async {
    final h = await open(tester);
    expect(alphaOf(tester, find.byIcon(AppIcons.learn)), 1);
    expect(alphaOf(tester, find.text('你好，我是你的 AI 学习伙伴')), 1);
    expect(alphaOf(tester, find.textContaining('卡住的题拍给我')), 1);
    await h.finish();
  });

  testWidgets('欢迎页：「开始」居中，不超过 360 dp 宽', (tester) async {
    final h = await open(tester);
    final button = tester.getRect(find.widgetWithText(AppButton, '开始'));
    expect(button.width, lessThanOrEqualTo(AppSizes.primaryActionMaxWidth));
    expect(button.center.dx, closeTo(1180 / 2, 1));
    expect(find.text('返回'), findsNothing);
    await h.finish();
  });

  testWidgets('档案页：返回在左、下一步在右；选了年级和教材才能往下', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('开始'));
    await h.settle(30);

    final back = tester.getRect(find.widgetWithText(AppButton, '返回'));
    final next = tester.getRect(find.widgetWithText(AppButton, '下一步'));
    expect(back.center.dx, lessThan(next.center.dx));
    expect(
      tester.widget<AppButton>(find.widgetWithText(AppButton, '下一步')).onPressed,
      isNull,
      reason: '还没选年级和教材',
    );

    await tester.tap(find.text('八年级'));
    await tester.tap(find.text('人教版'));
    await h.settle(10);
    expect(
      tester.widget<AppButton>(find.widgetWithText(AppButton, '下一步')).onPressed,
      isNotNull,
    );
    await h.finish();
  });

  testWidgets('点年级、教材：选中的有对勾，并且有"选中"的一声', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('开始'));
    await h.settle(30);
    h.feedback.player.played.clear();

    await tester.tap(find.text('八年级'));
    await h.settle(10);
    expect(h.feedback.player.sounds, [AppSound.select]);
    expect(
      find.descendant(
        of: find.widgetWithText(ChoiceTile, '八年级'),
        matching: find.byIcon(AppIcons.success),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.widgetWithText(ChoiceTile, '七年级'),
        matching: find.byIcon(AppIcons.success),
      ),
      findsNothing,
    );
    await h.finish();
  });

  testWidgets('换一步：新的一步从头来一遍入场动画，前面的先出来、后面的晚一点', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('开始'));
    await tester.pump(const Duration(milliseconds: 1)); // 换到下一步
    await tester.pump(const Duration(milliseconds: 1)); // 延迟到点，开始动画
    await tester.pump(const Duration(milliseconds: 150));
    final title = alphaOf(tester, find.text('先认识一下你'));
    final grade = alphaOf(tester, find.text('年级'));
    expect(title, lessThan(1));
    expect(grade, lessThan(title), reason: '年级那一块比标题晚开始');

    await h.settle(40);
    expect(alphaOf(tester, find.text('先认识一下你')), 1);
    expect(alphaOf(tester, find.text('年级')), 1);
    await h.finish();
  });

  testWidgets('"减少动态效果"：内容直接出现', (tester) async {
    final h = AppHarness(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await h.start(withProfile: false);
    await tester.pump();
    expect(alphaOf(tester, find.text('你好，我是你的 AI 学习伙伴')), 1);
    await h.finish();
  });
}
