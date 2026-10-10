import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

class _Events implements FeedbackSink {
  final fired = <FeedbackEvent>[];

  @override
  void fire(FeedbackEvent event) => fired.add(event);
}

void main() {
  late _Events events;

  setUp(() => events = _Events());

  Future<void> pumpTile(
    WidgetTester tester, {
    bool selected = false,
    VoidCallback? onTap,
    String? subtitle,
  }) => tester.pumpWidget(
    designApp(
      AppFeedbackScope(
        sink: events,
        child: Center(
          child: SizedBox(
            width: 300,
            child: ChoiceTile(
              title: const Text('八年级'),
              subtitle: subtitle,
              selected: selected,
              onTap: onTap,
            ),
          ),
        ),
      ),
    ),
  );

  group('ChoiceTile', () {
    testWidgets('点一下：回调一次，有一声"选中"', (tester) async {
      var taps = 0;
      await pumpTile(tester, onTap: () => taps++);
      await tester.tap(find.text('八年级'));
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(events.fired, [FeedbackEvent.select]);
    });

    testWidgets('没传 onTap（不能点）：没有回调，也没有声音', (tester) async {
      await pumpTile(tester);
      await tester.tap(find.text('八年级'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(events.fired, isEmpty);
    });

    testWidgets('有底边：整块比内容多出一条底边的高度，按下去会下沉', (tester) async {
      await pumpTile(tester, onTap: () {});
      final whole = tester.getSize(find.byType(PressDepth)).height;
      final body = tester
          .getSize(
            find.descendant(
              of: find.byType(PressDepth),
              matching: find.byType(AnimatedContainer),
            ),
          )
          .height;
      expect(whole - body, AppSizes.pressDepth);
      expect(body, greaterThanOrEqualTo(AppSizes.buttonLarge));

      final restTop = tester.getTopLeft(find.text('八年级')).dy;
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ChoiceTile)),
      );
      await tester.pump(); // 动画从下一帧开始计时
      await tester.pump(const Duration(milliseconds: 600));
      expect(
        tester.getTopLeft(find.text('八年级')).dy - restTop,
        closeTo(AppSizes.pressDepth, 0.1),
        reason: '按下时文字跟着本体下沉一个底边的深度',
      );
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(tester.getTopLeft(find.text('八年级')).dy, closeTo(restTop, 0.1));
    });

    testWidgets('选中：有对勾；没选中：没有', (tester) async {
      await pumpTile(tester, selected: true, onTap: () {});
      expect(find.byIcon(AppIcons.success), findsOneWidget);
      await pumpTile(tester, onTap: () {});
      expect(find.byIcon(AppIcons.success), findsNothing);
    });

    testWidgets('读屏：说明是单选项、是否选中', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpTile(tester, selected: true, onTap: () {});
      final node = tester.getSemantics(find.byType(ChoiceTile));
      expect(node.flagsCollection.isSelected.toBoolOrNull(), isTrue);
      handle.dispose();
    });

    testWidgets('带说明文字时一起显示', (tester) async {
      await pumpTile(tester, subtitle: '上学期', onTap: () {});
      expect(find.text('上学期'), findsOneWidget);
    });
  });
}
