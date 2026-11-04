import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

void main() {
  testWidgets('下拉真实选择、标记当前项，支持 null 作为全部并同步外部值', (tester) async {
    int? selected = 7;
    await tester.pumpWidget(
      designApp(
        StatefulBuilder(
          builder: (context, setState) => Center(
            child: SizedBox(
              width: 160,
              child: AppSelect<int?>(
                label: '年级',
                value: selected,
                items: const [
                  AppSelectItem(value: null, label: '全部'),
                  AppSelectItem(value: 7, label: '七年级'),
                  AppSelectItem(value: 8, label: '八年级'),
                ],
                onChanged: (value) => setState(() => selected = value),
              ),
            ),
          ),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('年级，七年级'), findsOneWidget);
    expect(
      tester.getSize(find.byType(AppSelect<int?>)).height,
      greaterThanOrEqualTo(AppSizes.minTouchTarget),
    );
    await tester.tap(find.text('七年级'));
    await tester.pumpAndSettle();
    expect(find.byIcon(AppIcons.check), findsOneWidget);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    expect(selected, isNull);
    expect(find.bySemanticsLabel('年级，全部'), findsOneWidget);
    await tester.tap(find.text('全部'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('八年级'));
    await tester.pumpAndSettle();
    expect(selected, 8);
    expect(find.bySemanticsLabel('年级，八年级'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('打开的菜单不描边：面板和菜单项里都没有带边框的形状', (tester) async {
    await pumpDesign(
      tester,
      AppSelect<int>(
        label: '显示方式',
        value: 0,
        items: const [
          AppSelectItem(value: 0, label: '地图'),
          AppSelectItem(value: 1, label: '列表'),
        ],
        onChanged: (_) {},
      ),
    );
    await tester.tap(find.text('地图'));
    await tester.pumpAndSettle();
    expect(find.text('列表'), findsOneWidget);
    final sided = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .where((box) {
          final d = box.decoration;
          if (d is! ShapeDecoration) return false;
          final shape = d.shape;
          return shape is OutlinedBorder && shape.side != BorderSide.none;
        });
    expect(sided, isEmpty, reason: '菜单不画描边（03 第 2.7 节）');
  });

  testWidgets('键盘打开、Escape 关闭而不改变值', (tester) async {
    var changes = 0;
    await pumpDesign(
      tester,
      AppSelect<int>(
        label: '显示方式',
        value: 0,
        items: const [
          AppSelectItem(value: 0, label: '地图'),
          AppSelectItem(value: 1, label: '列表'),
        ],
        onChanged: (_) => changes++,
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('列表'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('列表'), findsNothing);
    expect(changes, 0);
  });

  testWidgets('禁用时不打开菜单，大字号长文案不溢出', (tester) async {
    await pumpDesign(
      tester,
      const AppSelect<int>(
        label: '显示方式',
        value: 0,
        items: [
          AppSelectItem(value: 0, label: '很长的已选显示方式名称'),
          AppSelectItem(value: 1, label: '列表'),
        ],
        onChanged: null,
      ),
      width: 140,
      textScaler: const TextScaler.linear(1.3),
    );
    await tester.tap(find.text('很长的已选显示方式名称'));
    await tester.pumpAndSettle();
    expect(find.text('列表'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
