import 'dart:convert';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'design_harness.dart';

/// 手写工具托盘（docs/product/features/tutor.md「手写工具托盘」）：药丸形浮条、工具探出头、选中的抬高、
/// 放不下时横向滚动、触摸不穿过去。
void main() {
  // 1×1 的透明 PNG：只要有个图可摆，尺寸由 AppTrayTool 自己定
  final image = MemoryImage(
    base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
    ),
  );
  const names = ['笔', '铅笔', '橡皮'];

  Widget tray({
    int selected = 0,
    ValueChanged<int>? onTool,
    VoidCallback? onUndo,
    VoidCallback? onRedo,
    VoidCallback? onColor,
  }) => AppToolTray(
    leading: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTrayButton(icon: AppIcons.undo, tooltip: '撤销', onPressed: onUndo),
        AppTrayButton(icon: AppIcons.redo, tooltip: '重做', onPressed: onRedo),
      ],
    ),
    tools: [
      for (var i = 0; i < names.length; i++)
        AppTrayTool(
          key: Key('tool$i'),
          image: image,
          imageSize: const Size(34, 67),
          label: names[i],
          selected: selected == i,
          onPressed: () => onTool?.call(i),
        ),
    ],
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppColorSwatch(
          key: const Key('color'),
          color: const Color(0xFF1F4FD0),
          selected: false,
          onTap: onColor ?? () {},
          label: '蓝色',
        ),
      ],
    ),
  );

  Rect imageOf(WidgetTester tester, int tool) => tester.getRect(
    find.descendant(
      of: find.byKey(Key('tool$tool')),
      matching: find.byType(Image),
    ),
  );

  Future<void> settleTaps(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 300));

  group('外形', () {
    testWidgets('高 72 的药丸形浮条：浅色底、轻阴影、不描边', (tester) async {
      await pumpDesign(tester, tray());
      expect(
        tester.getSize(find.byType(AppToolTray)).height,
        AppSizes.toolTrayHeight,
      );
      final decoration = shapeOf(tester, find.byType(AppToolTray));
      expect(decoration.shape, isA<StadiumBorder>());
      expect((decoration.shape as StadiumBorder).side, BorderSide.none);
      expect(
        decoration.color,
        AppTheme.light().colorScheme.surfaceContainerLowest,
      );
      expect(decoration.shadows, isNotEmpty);
    });

    testWidgets('深色主题：底色是"块"那一层，比画布亮一档，和别的悬浮层一样', (tester) async {
      await pumpDesign(tester, tray(), brightness: Brightness.dark);
      final decoration = shapeOf(tester, find.byType(AppToolTray));
      expect(decoration.color, AppColors.dark.block);
      expect(decoration.color, isNot(AppColors.dark.canvas));
    });

    testWidgets('只占内容那么宽，不撑满；三组从左到右：撤销重做、工具、笔色', (tester) async {
      await pumpDesign(tester, tray(), width: 900);
      final trayRect = tester.getRect(find.byType(AppToolTray));
      expect(trayRect.width, lessThan(600));
      final undo = tester.getRect(find.bySemanticsLabel('撤销'));
      final tool = tester.getRect(find.byKey(const Key('tool0')));
      final color = tester.getRect(find.byKey(const Key('color')));
      expect(undo.right, lessThanOrEqualTo(tool.left));
      expect(tool.right, lessThanOrEqualTo(color.left));
      // 三件工具紧挨着
      expect(tester.getRect(find.byKey(const Key('tool1'))).left, tool.right);
    });
  });

  group('工具', () {
    testWidgets('只有工具图的顶端探出浮条：没选中的探出 toolTrayPeek，选中的再高 toolTrayRaise', (
      tester,
    ) async {
      await pumpDesign(tester, tray(selected: 1));
      final bottom = tester.getRect(find.byType(AppToolTray)).bottom;
      expect(bottom - imageOf(tester, 0).top, AppSizes.toolTrayPeek);
      expect(
        bottom - imageOf(tester, 1).top,
        AppSizes.toolTrayPeek + AppSizes.toolTrayRaise,
      );
      expect(bottom - imageOf(tester, 2).top, AppSizes.toolTrayPeek);
    });

    testWidgets('图在自己的触控格里居中，格子 56 宽 × 整条浮条高', (tester) async {
      await pumpDesign(tester, tray());
      final slot = tester.getRect(find.byKey(const Key('tool0')));
      expect(
        slot.size,
        const Size(AppSizes.toolTrayToolWidth, AppSizes.toolTrayHeight),
      );
      expect(imageOf(tester, 0).center.dx, slot.center.dx);
      expect(imageOf(tester, 0).size, const Size(34, 67));
    });

    testWidgets('点一件工具：回调带上是哪一件；格子里图以外的地方也能点', (tester) async {
      final taps = <int>[];
      await pumpDesign(tester, tray(onTool: taps.add));
      await tester.tap(find.byKey(const Key('tool2')));
      await settleTaps(tester);
      expect(taps, [2]);
      final slot = tester.getRect(find.byKey(const Key('tool1')));
      await tester.tapAt(slot.topLeft + const Offset(2, 2));
      await settleTaps(tester);
      expect(taps, [2, 1]);
    });

    testWidgets('读屏：每件工具是带名字的按钮，选中的读作已选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpDesign(tester, tray(selected: 1));
      for (var i = 0; i < names.length; i++) {
        final flags = tester
            .getSemantics(find.bySemanticsLabel(names[i]))
            .getSemanticsData()
            .flagsCollection;
        expect(flags.isButton, isTrue, reason: names[i]);
        expect(flags.isSelected.toBoolOrNull(), i == 1, reason: names[i]);
      }
      handle.dispose();
    });

    testWidgets('选中的换了：弹簧把它抬上去（中途在两个位置之间），旧的落回去', (tester) async {
      await pumpDesign(tester, tray());
      final bottom = tester.getRect(find.byType(AppToolTray)).bottom;
      final raised = bottom - AppSizes.toolTrayPeek - AppSizes.toolTrayRaise;
      final rest = bottom - AppSizes.toolTrayPeek;
      expect(imageOf(tester, 0).top, raised);

      await pumpDesign(tester, tray(selected: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      final mid = imageOf(tester, 1).top;
      expect(mid, lessThan(rest), reason: '已经开始往上走');
      expect(mid, greaterThan(raised), reason: '还没到位');

      await tester.pumpAndSettle();
      expect(imageOf(tester, 1).top, raised);
      expect(imageOf(tester, 0).top, rest);
    });

    testWidgets('减少动态效果：直接到位，没有动画', (tester) async {
      disableAnimationsFor(tester);
      await pumpDesign(tester, tray());
      final bottom = tester.getRect(find.byType(AppToolTray)).bottom;
      await pumpDesign(tester, tray(selected: 2));
      await tester.pump();
      expect(
        imageOf(tester, 2).top,
        bottom - AppSizes.toolTrayPeek - AppSizes.toolTrayRaise,
      );
      expect(imageOf(tester, 0).top, bottom - AppSizes.toolTrayPeek);
    });
  });

  group('圆形图标按钮', () {
    testWidgets('触控 48 见方，里面是 40 的圆；点击回调，不能用时不回调、读屏读作不可用', (tester) async {
      final handle = tester.ensureSemantics();
      var undos = 0;
      await pumpDesign(tester, tray(onUndo: () => undos++));
      final undo = find.bySemanticsLabel('撤销');
      expect(tester.getSize(undo), const Size.square(AppSizes.minTouchTarget));
      final circle = find.descendant(
        of: undo,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox &&
              w.decoration is ShapeDecoration &&
              (w.decoration as ShapeDecoration).shape is CircleBorder,
        ),
      );
      expect(
        tester.getSize(circle),
        const Size.square(AppSizes.toolTrayButton),
      );

      await tester.tap(undo);
      await settleTaps(tester);
      expect(undos, 1);

      final redo = find.bySemanticsLabel('重做');
      await tester.tap(redo);
      await settleTaps(tester);
      final flags = tester
          .getSemantics(redo)
          .getSemanticsData()
          .flagsCollection;
      expect(
        flags.isEnabled.toBoolOrNull(),
        isFalse,
        reason: '读屏知道它有"可用 / 不可用"两种状态，现在是不可用',
      );
      handle.dispose();
    });

    testWidgets('不能用的按钮底色更淡、图标变灰', (tester) async {
      await pumpDesign(tester, tray(onUndo: () {}));
      Color fill(String label) =>
          ((tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: find.bySemanticsLabel(label),
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration)
                  as ShapeDecoration)
              .color ??
          const Color(0x00000000);
      expect(fill('重做').a, lessThan(fill('撤销').a));
    });
  });

  group('放不下时', () {
    testWidgets('窄窗：浮条撑到可用宽度，内部横向滚动，不溢出、不缩小', (tester) async {
      await pumpDesign(tester, tray(), width: 300);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(AppToolTray)).width, 300);
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.position.maxScrollExtent, greaterThan(0));
      // 工具没被缩小
      expect(
        tester.getSize(find.byKey(const Key('tool0'))),
        const Size(AppSizes.toolTrayToolWidth, AppSizes.toolTrayHeight),
      );
      await tester.drag(find.byType(AppToolTray), const Offset(-200, 0));
      await settleTaps(tester);
      expect(scrollable.position.pixels, greaterThan(0));
    });

    testWidgets('放得下：不滚动', (tester) async {
      await pumpDesign(tester, tray(), width: 900);
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.position.maxScrollExtent, 0);
    });
  });

  testWidgets('触摸不穿过去：落在浮条上不会到下面的画布，落在浮条外面才会', (tester) async {
    var downs = 0;
    await tester.pumpWidget(
      designApp(
        Stack(
          children: [
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) => downs++,
              ),
            ),
            Align(alignment: Alignment.bottomCenter, child: tray()),
          ],
        ),
      ),
    );
    final rect = tester.getRect(find.byType(AppToolTray));
    // 浮条上没有按钮的地方：左端内边距里（圆角内侧）
    await tester.tapAt(rect.centerLeft + const Offset(8, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(downs, 0, reason: '手指或笔落在浮条上，下面的原生画布不该收到');
    await tester.tapAt(rect.topCenter - const Offset(0, 12));
    await tester.pump(const Duration(milliseconds: 300));
    expect(downs, 1);
  });
}
