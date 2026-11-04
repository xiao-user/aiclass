import 'dart:math' as math;

import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/explain_controller.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_tutor.dart';

const _started = TutorEvent.turnStarted(turnId: 't1', status: '正在备课板书…');
const _done = TutorEvent.turnCompleted(
  turnId: 't1',
  phase: TutorPhase.completed,
  awaiting: AwaitingInput(),
  hint: HintState(available: false, lockedReason: HintLockReason.maxReached),
);

TutorEvent _beat(String id, String say, List<BoardAct> acts) =>
    TutorEvent.blockCompleted(
      turnId: 't1',
      block: TutorBlock.beat(id: id, say: say, acts: acts),
    );

BoardAct _card(String id, String kind, String title, {int at = 0}) => BoardAct(
  act: BoardActKind.card,
  card: id,
  kind: kind,
  title: title,
  at: at,
);

BoardAct _write(
  String id,
  String content, {
  String kind = 'text',
  int at = 0,
}) => BoardAct(
  act: BoardActKind.write,
  line: id,
  content: content,
  kind: kind,
  at: at,
);

BoardAct _mark(BoardActKind kind, String line, {int at = 0}) =>
    BoardAct(act: kind, line: line, at: at);

/// 第一拍 7 个字（0.7 秒）：开卡、第 2 个字写一行、第 4 个字把它亮起来。
final _first = _beat('b1', '先看已知条件。', [
  _card('c1', 'given', '已知'),
  _write('l1', '进价 80 元', at: 2),
  _mark(BoardActKind.highlight, 'l1', at: 4),
]);

/// 第二拍 5 个字（0.5 秒）：开解题卡、第 3 个字写一个公式、第 4 个字圈起来。
final _second = _beat('b2', '再列个方程。', [
  _card('c2', 'step', '列式'),
  _write('l2', '0.8x=96', kind: 'formula', at: 3),
  _mark(BoardActKind.circle, 'l2', at: 4),
]);

/// 让播放往前走 [milliseconds] 毫秒。一帧最多推进 100 毫秒，所以分小步 pump。
Future<void> play(WidgetTester tester, int milliseconds) async {
  for (var left = milliseconds; left > 0; left -= 50) {
    await tester.pump(Duration(milliseconds: math.min(50, left)));
  }
}

Future<(AppHarness, FakeTutor)> open(
  WidgetTester tester, {
  Size size = const Size(1180, 820),
}) async {
  final fake = FakeTutor();
  final h = AppHarness(tester);
  await h.start(
    size: size,
    overrides: [tutorRepositoryProvider.overrideWithValue(fake)],
  );
  h.go(AppRoutes.explain('s1'));
  await tester.pump();
  await tester.pump();
  return (h, fake);
}

/// 把事件放进最近一条流，让界面收到。
Future<void> deliver(
  WidgetTester tester,
  FakeTutor fake,
  List<TutorEvent> events,
) async {
  events.forEach(fake.last.add);
  await tester.pump();
  await tester.pump();
}

List<AppBoardLine> boardLines(WidgetTester tester) => tester
    .widgetList<AppBoardLine>(find.byType(AppBoardLine))
    .toList(growable: false);

/// 字幕：页面里最后一个 MathText（前面的是题目和板上的行）。
String caption(WidgetTester tester) =>
    tester.widgetList<MathText>(find.byType(MathText)).last.source;

/// 图标按钮：按 tooltip 找（`AppIconButton` 的 tooltip 是 forui 的，不是 Material 的 `Tooltip`）。
/// App 切到后台再回来，要按系统的顺序走：resumed → inactive → hidden → paused，回来反过来。
void leaveApp(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

void returnToApp(WidgetTester tester) {
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
}

Finder tooltip(String message) => find.byWidgetPredicate(
  (widget) =>
      widget is AppIconButton &&
          widget.tooltip == (message == '继续' ? '继续讲解' : message) ||
      widget is AppButton &&
          widget.label == (message == '继续' ? '继续讲解' : message),
);

Future<void> pauseForControls(WidgetTester tester) async {
  if (tooltip('暂停').evaluate().isNotEmpty) {
    await tester.tap(tooltip('暂停'));
    await tester.pump();
  }
}

Finder progress(String value) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.key == const ValueKey('explain-playback-state') &&
      widget.properties.value == value,
);

void main() {
  testWidgets('进来就向讲题服务要这块板；等第一拍的时候显示正在备课', (tester) async {
    final (h, fake) = await open(tester);
    expect(fake.requests, [
      const StudentInput.command(command: TutorCommand.showExplanation),
    ]);
    await deliver(tester, fake, [_started]);
    expect(find.text('正在备课板书…'), findsWidgets);
    expect(find.byType(AppBoardCard), findsNothing);
    expect(find.text('板书讲解'), findsOneWidget);
    await fake.last.close();
    await h.finish();
  });

  testWidgets('一拍一拍播：字幕逐字出来，动作在说到那个字时发生', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);

    // 第 0 个字：开卡，还没有行
    expect(find.text('已知'), findsWidgets);
    expect(boardLines(tester), isEmpty);
    expect(caption(tester), '');

    await play(tester, 250); // 说到第 2 个字
    expect(caption(tester), '先看');
    expect(boardLines(tester), hasLength(1));
    expect(boardLines(tester).single.content, '进价 80 元');
    expect(boardLines(tester).single.highlighted, isFalse);

    await play(tester, 200); // 第 4 个字：亮起来
    expect(caption(tester), '先看已知');
    expect(boardLines(tester).single.highlighted, isTrue);

    await play(tester, 300); // 7 个字说完
    expect(caption(tester), '先看已知条件。');

    await play(tester, 500); // 停 0.4 秒后进第二拍
    expect(find.text('列式'), findsWidgets);
    expect(progress('2 / 2'), findsOneWidget);
    final first = boardLines(tester).first;
    expect(first.content, '进价 80 元');
    expect(first.highlighted, isTrue, reason: '第二拍的公式还没写，上一处还亮着');

    await play(tester, 400); // 第二拍说到第 4 个字：公式写上了，圈起来
    final lines = boardLines(tester);
    expect(lines.map((l) => l.content), ['进价 80 元', '0.8x=96']);
    expect(lines.last.formula, isTrue);
    expect(lines.last.circled, isTrue);
    await h.finish();
  });

  testWidgets('读屏：每一拍的话是一个会播报的标签', (tester) async {
    final handle = tester.ensureSemantics();
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _done]);
    await play(tester, 200);
    expect(find.bySemanticsLabel('先看已知条件。'), findsOneWidget);
    handle.dispose();
    await h.finish();
  });

  testWidgets('暂停：字幕和板都停住，继续后接着走', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 300);
    expect(caption(tester), '先看已');
    final line = boardLines(tester).single;
    final writing = line.writing!;
    final beforePaint = writing.value.progress;
    await play(tester, 50);
    expect(boardLines(tester).single, same(line), reason: '半个字幕字的进度不重建板书');
    expect(writing.value.progress, greaterThan(beforePaint));
    final position = writing.value.progress;
    expect(position, inExclusiveRange(0, 1));
    expect(writing.value.showPen, isTrue);

    expect(tester.widget<AppIconButton>(tooltip('暂停')).icon, AppIcons.pause);
    await tester.tap(tooltip('暂停'));
    await tester.pump();
    await play(tester, 2000);
    expect(caption(tester), '先看已');
    expect(writing.value.progress, position, reason: '暂停时笔与文字同时停住');
    expect(tester.widget<AppIconButton>(tooltip('继续')).icon, AppIcons.play);

    await tester.tap(tooltip('继续'));
    await tester.pump();
    await play(tester, 200);
    expect(caption(tester), '先看已知条');
    expect(writing.value.progress, greaterThan(position));
    await h.finish();
  });

  testWidgets('上一步 / 下一步：跳到那一拍的开头接着播，板按位置重算', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 300);

    await pauseForControls(tester);
    await tester.tap(tooltip('下一步'));
    await tester.pump();
    expect(progress('2 / 2'), findsOneWidget);
    expect(find.text('列式'), findsWidgets);
    expect(boardLines(tester).single.content, '进价 80 元', reason: '第一拍整拍做完了');
    expect(boardLines(tester).single.highlighted, isTrue);
    await play(tester, 400);
    expect(boardLines(tester), hasLength(2));

    await pauseForControls(tester);
    await tester.tap(tooltip('上一步'));
    await tester.pump();
    expect(progress('1 / 2'), findsOneWidget);
    expect(find.text('列式'), findsNothing, reason: '回到第一拍，第二拍的卡片收起来');
    expect(boardLines(tester), isEmpty, reason: '回到第一拍的开头，那一行还没写');
    await play(tester, 300);
    expect(boardLines(tester), hasLength(1));
    await h.finish();
  });

  testWidgets('暂停时点下一步：直接接着播', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await tester.tap(tooltip('暂停'));
    await tester.pump();
    await pauseForControls(tester);
    await tester.tap(tooltip('下一步'));
    await tester.pump();
    expect(tooltip('暂停'), findsOneWidget, reason: '不再是暂停的状态');
    await play(tester, 300);
    expect(caption(tester), '再列个');
    await h.finish();
  });

  testWidgets('网关把同一拍发了两次：只收一次', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _first, _second, _done]);
    expect(progress('1 / 2'), findsOneWidget);
    await h.finish();
  });

  testWidgets('卡了一下（一帧隔了很久）也不会一下子跳过好几句', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await tester.pump(const Duration(milliseconds: 16)); // 播放的第一帧只记起点
    await tester.pump(const Duration(seconds: 30));
    expect(progress('1 / 2'), findsOneWidget);
    expect(caption(tester).runes.length, lessThanOrEqualTo(1));
    await h.finish();
  });

  testWidgets('语速菜单直接选择倍速，保留暂停和当前位置', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await tester.tap(tooltip('暂停'));
    await tester.pump();
    expect(find.text('标准语速'), findsOneWidget);
    await tester.tap(find.text('标准语速'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.text('1.25×'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tooltip('继续讲解'), findsOneWidget);
    expect(progress('1 / 2'), findsOneWidget);
    expect(find.text('1.25×'), findsOneWidget);
    await tester.tap(tooltip('继续讲解'));
    await play(tester, 800);
    expect(caption(tester), '先看已知条件。');
    await tester.tap(find.text('1.25×'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    await tester.tap(find.text('1.5×'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.text('1.5×'), findsOneWidget);
    await h.finish();
  });

  testWidgets('跳过分析到下一分组，不重发模型请求', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await tester.tap(find.text('跳过分析'));
    await tester.pump();
    expect(progress('2 / 2'), findsOneWidget);
    expect(find.text('列式'), findsWidgets);
    expect(fake.requests, [
      const StudentInput.command(command: TutorCommand.showExplanation),
    ]);
    await h.finish();
  });

  testWidgets('追上了生成：显示正在想下一步，新的一拍到了接着播，播完有「再看一遍」', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first]);
    await play(tester, 1300); // 第一拍说完，又停了 0.4 秒
    expect(find.text('正在想下一步…'), findsOneWidget);
    expect(
      tester.widget<AiStatusLine>(find.byType(AiStatusLine)).running,
      isTrue,
    );
    expect(find.text('先看已知条件。'), findsNothing);

    await deliver(tester, fake, [_second]);
    await play(tester, 300);
    expect(find.text('正在想下一步…'), findsNothing);
    expect(progress('2 / 2'), findsOneWidget);

    await deliver(tester, fake, [_done]);
    await play(tester, 1000);
    expect(find.text('看完了'), findsOneWidget);
    expect(find.text('再看一遍'), findsOneWidget);
    expect(tooltip('暂停'), findsNothing);

    await tester.tap(find.text('再看一遍'));
    await tester.pump();
    expect(progress('1 / 2'), findsOneWidget);
    expect(find.text('再看一遍'), findsNothing);
    expect(boardLines(tester), isEmpty);
    await h.finish();
  });

  testWidgets('没有板可看：网关说的那句话显示出来，没有播放器', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [
      _started,
      const TutorEvent.blockCompleted(
        turnId: 't1',
        block: TutorBlock.feedback(
          id: 'f',
          tone: FeedbackTone.neutral,
          markdown: '做完这道题再来看完整的讲解吧。',
        ),
      ),
      _done,
    ]);
    expect(find.text('做完这道题再来看完整的讲解吧。'), findsOneWidget);
    expect(find.byType(AppBoardCard), findsNothing);
    expect(tooltip('暂停'), findsNothing);
    await h.finish();
  });

  testWidgets('收完了一块都没有：说明还没准备好', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _done]);
    expect(find.text('这道题的完整讲解暂时没准备好。'), findsOneWidget);
    await h.finish();
  });

  testWidgets('出错：还没有拍就是整页错误 + 重试，重试会重新要', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [
      _started,
      const TutorEvent.error(code: 'internal', message: 'boom'),
    ]);
    expect(find.text('重试'), findsOneWidget);
    expect(find.byType(AppBoardCard), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();
    expect(fake.requests, hasLength(2));
    await deliver(tester, fake, [_started, _first, _done]);
    expect(find.text('已知'), findsWidgets);
    expect(find.text('重试'), findsNothing);
    await h.finish();
  });

  testWidgets('收到一半断了：已经到的照常播，下面有重试条', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first]);
    fake.last.addError(const NetworkException('offline'));
    await tester.pump();
    await tester.pump();
    expect(find.text('已知'), findsWidgets);
    expect(find.text('重试'), findsOneWidget);
    await play(tester, 300);
    expect(caption(tester), '先看已');
    // 播到收到的最后一拍的末尾：后面不会来了，不说“正在想”
    await play(tester, 1000);
    expect(find.text('后面的没能收到'), findsOneWidget);
    expect(find.text('正在想下一步…'), findsNothing);
    expect(
      tester.widget<AiStatusLine>(find.byType(AiStatusLine)).running,
      isFalse,
    );
    await h.finish();
  });

  testWidgets('重试以后从头看新的一块，不接着旧的位置', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second]);
    await play(tester, 1500); // 播到第二拍
    expect(progress('2 / 2'), findsOneWidget);
    fake.last.addError(const NetworkException('offline'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('重试'));
    await tester.pump();
    await tester.pump();
    await deliver(tester, fake, [_started, _first, _done]);
    expect(progress('1 / 1'), findsOneWidget);
    await play(tester, 300);
    expect(caption(tester), '先看已');
    await h.finish();
  });

  testWidgets('退出再进来：用已经收到的拍，从上次看到的那一拍接着看，不重新要', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await pauseForControls(tester);
    await tester.tap(tooltip('下一步'));
    await tester.pump();
    await play(tester, 200);
    expect(progress('2 / 2'), findsOneWidget);

    h.go(AppRoutes.home);
    await h.settle(6);
    h.go(AppRoutes.explain('s1'));
    await h.settle(6);
    expect(fake.requests, hasLength(1));
    expect(progress('2 / 2'), findsOneWidget);
    expect(find.text('列式'), findsWidgets);
    await h.finish();
  });

  testWidgets('看完了再进来：从头看', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 2200);
    expect(find.text('看完了'), findsOneWidget);

    h.go(AppRoutes.home);
    await h.settle(6);
    h.go(AppRoutes.explain('s1'));
    await h.settle(6);
    expect(progress('1 / 2'), findsOneWidget);
    await h.finish();
  });

  testWidgets('切走 App 自动暂停，回来接着播；自己按的暂停不被回来顶掉', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 300);

    leaveApp(tester);
    await play(tester, 2000);
    expect(caption(tester), '先看已');
    returnToApp(tester);
    await tester.pump();
    await play(tester, 200);
    expect(caption(tester), '先看已知条');

    await tester.tap(tooltip('暂停'));
    await tester.pump();
    leaveApp(tester);
    returnToApp(tester);
    await tester.pump();
    await play(tester, 1000);
    expect(caption(tester), '先看已知条', reason: '学生自己暂停的，回来还是暂停');
    await h.finish();
  });

  testWidgets('只收到 hidden（桌面窗口最小化，没有 paused）也自动暂停，回来接着播', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 300);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await play(tester, 2000);
    expect(caption(tester), '先看已');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await play(tester, 200);
    expect(caption(tester), '先看已知条');
    await h.finish();
  });

  testWidgets('再进来时上次的位置超出了现有的拍（板重新生成得更短）：落在最后一拍，不崩', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);

    h.go(AppRoutes.home);
    await h.settle(6);
    h.container.read(explainControllerProvider('s1').notifier).resumeBeat = 9;
    h.go(AppRoutes.explain('s1'));
    await h.settle(6);
    expect(progress('2 / 2'), findsOneWidget);
    expect(find.text('列式'), findsWidgets);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('减少动态效果：字幕整句直接出现，动作照常在那个字发生', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    expect(caption(tester), '先看已知条件。');
    expect(boardLines(tester), isEmpty);
    await play(tester, 250);
    expect(boardLines(tester), hasLength(1));
    expect(caption(tester), '先看已知条件。');
    await h.finish();
  });

  testWidgets('重讲这一段从当前分组的首拍开始，保留前文且不请求模型', (tester) async {
    final (h, fake) = await open(tester);
    final third = _beat('b3', '继续说明这一个等式为什么成立。', [
      _mark(BoardActKind.highlight, 'l2'),
    ]);
    await deliver(tester, fake, [_started, _first, _second, third, _done]);
    await play(tester, 2400);
    expect(progress('3 / 3'), findsOneWidget);
    await tester.tap(tooltip('暂停'));
    await tester.pump();
    final requests = List<StudentInput>.of(fake.requests);

    await pauseForControls(tester);
    await tester.tap(find.widgetWithText(AppButton, '重讲这一段'));
    await tester.pump();
    expect(progress('2 / 3'), findsOneWidget);
    expect(tooltip('暂停'), findsOneWidget);
    expect(boardLines(tester).map((line) => line.content), contains('进价 80 元'));
    expect(fake.requests, requests);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  // 字号放到“特大”（130%）也要放得下。

  for (final size in [
    const Size(390, 844),
    const Size(1000, 600),
    const Size(1180, 820),
  ]) {
    testWidgets('特大字号 $size：板、字幕、控制都放得下，不溢出', (tester) async {
      final (h, fake) = await open(tester, size: size);
      await tester.runAsync(
        () => h.container
            .read(preferencesProvider.notifier)
            .update((p) => p.copyWith(textScale: TextScaleOption.extraLarge)),
      );
      await deliver(tester, fake, [_started, _first, _second, _done]);
      await play(tester, 1400);
      expect(find.byType(AppBoardCard), findsWidgets);
      expect(tooltip('暂停'), findsOneWidget);
      expect(progress('2 / 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
    });
  }

  for (final size in [const Size(390, 844), const Size(834, 1194)]) {
    testWidgets('窄窗 / 竖屏 $size：板、字幕、控制都在，不溢出', (tester) async {
      final (h, fake) = await open(tester, size: size);
      await deliver(tester, fake, [_started, _first, _second, _done]);
      await play(tester, 1400);
      expect(find.byType(AppBoardCard), findsWidgets);
      await pauseForControls(tester);
      expect(tooltip('上一步'), findsOneWidget);
      expect(tooltip('继续讲解'), findsOneWidget);
      expect(find.text('内容由AI生成'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await h.finish();
    });
  }
}
