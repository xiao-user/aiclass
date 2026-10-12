import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

List<QuestionTab> _tabs(int count, {Set<int> done = const {}}) => [
  for (var i = 0; i < count; i++)
    QuestionTab(
      label: '${i + 1}',
      selectedLabel: '第 ${i + 1} 题',
      semanticsLabel: done.contains(i) ? '第 ${i + 1} 题，已讲完' : '第 ${i + 1} 题',
      done: done.contains(i),
    ),
];

void main() {
  Future<void> pumpTabs(
    WidgetTester tester, {
    required List<QuestionTab> tabs,
    required int selected,
    ValueChanged<int>? onSelected,
    double width = 600,
  }) => tester.pumpWidget(
    designApp(
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: width,
          child: AppQuestionTabs(
            tabs: tabs,
            selected: selected,
            onSelected: onSelected ?? (_) {},
          ),
        ),
      ),
    ),
  );

  group('题号条', () {
    testWidgets('选中的写完整名字，其余只写题号', (tester) async {
      await pumpTabs(tester, tabs: _tabs(3), selected: 1);
      expect(find.text('第 2 题'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('第 1 题'), findsNothing);
      expect(find.text('2'), findsNothing);
    });

    testWidgets('点哪个就回调哪个的序号；点已选中的也回调（由页面决定要不要动）', (tester) async {
      final taps = <int>[];
      await pumpTabs(tester, tabs: _tabs(3), selected: 0, onSelected: taps.add);
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('第 1 题'));
      await tester.pumpAndSettle();
      expect(taps, [2, 0]);
    });

    testWidgets('讲完的带对勾（对错不只靠颜色）', (tester) async {
      await pumpTabs(tester, tabs: _tabs(3, done: {2}), selected: 0);
      final check = find.byIcon(AppIcons.check);
      expect(check, findsOneWidget);
      // 对勾在第 3 个胶囊里
      expect(
        find.descendant(of: find.byType(AppQuestionTabs), matching: check),
        findsOneWidget,
      );
      expect(
        tester.getCenter(check).dx,
        greaterThan(tester.getCenter(find.text('第 1 题')).dx),
      );
    });

    testWidgets('读屏：每个胶囊是按钮，带文字，选中的标出选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTabs(tester, tabs: _tabs(3, done: {2}), selected: 1);
      expect(
        tester.getSemantics(find.text('第 2 题')),
        matchesSemantics(
          label: '第 2 题',
          isButton: true,
          isSelected: true,
          hasSelectedState: true,
          hasTapAction: true,
        ),
      );
      expect(find.bySemanticsLabel('第 3 题，已讲完'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('胶囊的触控高度 ≥ 48', (tester) async {
      await pumpTabs(tester, tabs: _tabs(3), selected: 0);
      final box = tester.getRect(find.byType(AppQuestionTabs));
      expect(box.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    });

    testWidgets('放不下时能横向滚动，选中的自动滚到看得见', (tester) async {
      await pumpTabs(tester, tabs: _tabs(30), selected: 0, width: 320);
      await tester.pumpAndSettle();
      // 第 25 个在视口右边之外
      expect(tester.getCenter(find.text('25')).dx, greaterThan(320));

      await pumpTabs(tester, tabs: _tabs(30), selected: 24, width: 320);
      await tester.pumpAndSettle();
      final selected = find.text('第 25 题');
      expect(selected, findsOneWidget);
      final center = tester.getCenter(selected).dx;
      expect(center, inInclusiveRange(0, 320));
    });

    testWidgets('选中的换了，新选中的滚进视口', (tester) async {
      var selected = 0;
      late StateSetter update;
      await tester.pumpWidget(
        designApp(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) {
                  update = setState;
                  return AppQuestionTabs(
                    tabs: _tabs(30),
                    selected: selected,
                    onSelected: (_) {},
                  );
                },
              ),
            ),
          ),
        ),
      );
      update(() => selected = 20);
      await tester.pumpAndSettle();
      final center = tester.getCenter(find.text('第 21 题')).dx;
      expect(center, inInclusiveRange(0, 320));
    });

    testWidgets('减少动态效果时也能正常切换', (tester) async {
      disableAnimationsFor(tester);
      final taps = <int>[];
      await pumpTabs(tester, tabs: _tabs(3), selected: 0, onSelected: taps.add);
      await tester.tap(find.text('2'));
      await tester.pumpAndSettle();
      expect(taps, [1]);
    });

    testWidgets('字号放大到 130% 也不溢出', (tester) async {
      await tester.pumpWidget(
        designApp(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 320,
              child: AppQuestionTabs(
                tabs: _tabs(6, done: {1}),
                selected: 2,
                onSelected: (_) {},
              ),
            ),
          ),
          textScaler: const TextScaler.linear(1.3),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
