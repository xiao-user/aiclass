import 'dart:math' as math;

import 'package:aiclass_pad/app/router/app_router.dart';
import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/core/platform/speech_engine.dart';
import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/tutor/data/tutor_providers.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_block.dart';
import 'package:aiclass_pad/features/tutor/domain/tutor_protocol.dart';
import 'package:aiclass_pad/features/tutor/presentation/explain_controller.dart';
import 'package:aiclass_pad/features/tutor/presentation/widgets/problem_explain_button.dart';
import 'package:aiclass_pad/shared/data/settings_providers.dart';
import 'package:aiclass_pad/shared/domain/app_preferences.dart';
import 'package:aiclass_pad/shared/domain/parent_settings.dart';
import 'package:aiclass_pad/shared/domain/problem.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';
import '../../support/fake_speech.dart';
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

/// 白天（不在安静时段）：语音的测试要固定时间，安静时段进来是静音。
class _At extends Clock {
  const _At(this.time);
  final DateTime time;
  @override
  DateTime now() => time;
}

final daytime = DateTime(2026, 11, 10, 19);
final lateNight = DateTime(2026, 11, 10, 22);

Future<(AppHarness, FakeTutor)> open(
  WidgetTester tester, {
  Size size = const Size(1180, 820),
  SpeechEngine? speech,
  DateTime? now,
  List<Override> overrides = const [],
}) async {
  final fake = FakeTutor();
  final h = AppHarness(tester);
  await h.start(
    size: size,
    overrides: [
      tutorRepositoryProvider.overrideWithValue(fake),
      if (speech != null) speechEngineProvider.overrideWithValue(speech),
      if (speech != null || now != null)
        clockProvider.overrideWithValue(_At(now ?? daytime)),
      ...overrides,
    ],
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

/// 字幕里已经讲到的那部分（正文色的那段）；字幕区不是一句话（等生成、播完）时是空的。
String caption(WidgetTester tester) {
  final found = find.byType(AppLessonCaption);
  if (found.evaluate().isEmpty) return '';
  final line = tester.widget<AppLessonCaption>(found);
  return line.text.substring(0, line.spokenUpTo);
}

/// 字幕区显示的整句话（讲到的 + 还没讲到的）。
String fullCaption(WidgetTester tester) =>
    tester.widget<AppLessonCaption>(find.byType(AppLessonCaption)).text;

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

/// 字幕区的语速菜单：点当前的语速（[current]），再选 [choice]。
Future<void> chooseSpeed(WidgetTester tester, String current, String choice) async {
  await tester.tap(find.text(current));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
  await tester.tap(find.text(choice).last);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump();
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

  testWidgets('一拍一拍播：字幕整句显示、讲到的逐字变色，动作在说到那个字时发生', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);

    // 第 0 个字：开卡，还没有行；字幕区已经是整句话，一个字都还没讲到
    expect(find.text('已知'), findsWidgets);
    expect(boardLines(tester), isEmpty);
    expect(caption(tester), '');
    expect(fullCaption(tester), '先看已知条件。');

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

  testWidgets('语速菜单（字幕区）直接选倍速：暂停的保持暂停，位置不变；有 0.75× 可以放慢', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await tester.tap(tooltip('暂停'));
    await tester.pump();
    await chooseSpeed(tester, '标准语速', '1.25×');
    expect(tooltip('继续讲解'), findsOneWidget);
    expect(progress('1 / 2'), findsOneWidget);
    expect(find.text('1.25×'), findsOneWidget);
    await tester.tap(tooltip('继续讲解'));
    await play(tester, 700); // 1.25 倍：7 个字 0.56 秒
    expect(caption(tester), '先看已知条件。');
    await chooseSpeed(tester, '1.25×', '0.75×');
    expect(find.text('0.75×'), findsOneWidget);
    expect(tooltip('暂停'), findsOneWidget, reason: '换语速不暂停');
    await h.finish();
  });

  testWidgets('下一步（原来的跳过分析）到下一分组，不重发模型请求', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await tester.tap(tooltip('下一步'));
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
    expect(tooltip('再看一遍'), findsOneWidget);
    expect(tooltip('暂停'), findsNothing);

    await tester.tap(tooltip('再看一遍'));
    await tester.pump();
    expect(progress('1 / 2'), findsOneWidget);
    expect(tooltip('再看一遍'), findsNothing);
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

  testWidgets('点步骤跳转：点组标题从这一组的开头讲，保留前文且不请求模型', (tester) async {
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

    await tester.tap(find.text('列式'));
    await tester.pump();
    expect(progress('2 / 3'), findsOneWidget);
    expect(tooltip('暂停'), findsOneWidget, reason: '跳过去就接着播');
    expect(boardLines(tester).map((line) => line.content), ['进价 80 元']);
    expect(fake.requests, requests);
    expect(tester.takeException(), isNull);
    await h.finish();
  });

  testWidgets('点某一行：从写这一行的那一句开头讲', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 1600);
    expect(boardLines(tester), hasLength(2));
    await tester.tap(find.byWidgetPredicate((w) => w is AppBoardLine && w.content == '进价 80 元'));
    await tester.pump();
    expect(progress('1 / 2'), findsOneWidget);
    expect(caption(tester), '');
    expect(boardLines(tester), isEmpty, reason: '回到写这一行的那一句开头，后面的先收起');
    await h.finish();
  });

  testWidgets('重听这一句：这一句从头讲，板回到这一句开始时的样子', (tester) async {
    final (h, fake) = await open(tester);
    await deliver(tester, fake, [_started, _first, _second, _done]);
    await play(tester, 1600); // 第二拍说到一半
    expect(progress('2 / 2'), findsOneWidget);
    expect(boardLines(tester), hasLength(2));
    await tester.tap(find.widgetWithText(AppButton, '重听这一句'));
    await tester.pump();
    expect(progress('2 / 2'), findsOneWidget);
    expect(caption(tester), '');
    expect(boardLines(tester).map((l) => l.content), ['进价 80 元']);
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

  group('语音讲解（explain.md「语音讲解」）', () {
    /// 开着语音进来，收到两拍，语音开始念第一拍。
    Future<(AppHarness, FakeTutor, FakeSpeechEngine)> listen(
      WidgetTester tester, {
      DateTime? now,
      List<Override> overrides = const [],
      bool available = true,
    }) async {
      final speech = FakeSpeechEngine(isAvailable: available);
      final (h, fake) = await open(
        tester,
        speech: speech,
        now: now,
        overrides: overrides,
      );
      await deliver(tester, fake, [_started, _first, _second, _done]);
      await tester.pump();
      return (h, fake, speech);
    }

    AppIconButton voiceButton(WidgetTester tester) => tester.widget<AppIconButton>(
      find.byWidgetPredicate(
        (w) => w is AppIconButton && w.icon == AppIcons.sound,
      ),
    );

    testWidgets('念的就是字幕这句话；字幕和动作跟着语音报的进度走，不按时间跑', (tester) async {
      final (h, _, speech) = await listen(tester);
      expect(speech.lastText, '先看已知条件。');
      expect(voiceButton(tester).selected, isTrue);
      expect(voiceButton(tester).tooltip, '静音');

      speech
        ..start()
        ..progress(0, 2);
      await play(tester, 100);
      expect(caption(tester), '先看');
      expect(boardLines(tester).single.highlighted, isFalse);

      await play(tester, 3000); // 语音没往下报：字幕不动
      expect(caption(tester), '先看');

      speech.progress(2, 4);
      await play(tester, 100);
      expect(caption(tester), '先看已知');
      expect(boardLines(tester).single.highlighted, isTrue, reason: '说到第 4 个字亮起来');
      await h.finish();
    });

    testWidgets('一句没念完不进下一句；念完停 0.4 秒，接着念下一句', (tester) async {
      final (h, _, speech) = await listen(tester);
      speech
        ..start()
        ..progress(0, 7);
      await play(tester, 2000);
      expect(progress('1 / 2'), findsOneWidget, reason: '字幕走完了，语音还在念');
      speech.done();
      await play(tester, 300);
      expect(progress('1 / 2'), findsOneWidget);
      await play(tester, 200);
      expect(progress('2 / 2'), findsOneWidget);
      expect(speech.lastText, '再列个方程。');
      await h.finish();
    });

    testWidgets('暂停：语音停；继续：从这句里最近的标点处重念，画面不往回退', (tester) async {
      const say = '先看题目，再看已知条件。';
      final speech = FakeSpeechEngine();
      final (h, fake) = await open(tester, speech: speech);
      await deliver(tester, fake, [
        _started,
        _beat('b1', say, [_card('c1', 'given', '已知')]),
        _done,
      ]);
      await tester.pump();
      speech
        ..start()
        ..progress(0, 8);
      await play(tester, 100);
      expect(caption(tester), '先看题目，再看已');

      await tester.tap(tooltip('暂停'));
      await tester.pump();
      expect(speech.speaking, isFalse);
      expect(speech.stops, greaterThanOrEqualTo(1));

      await tester.tap(tooltip('继续'));
      await tester.pump();
      expect(speech.lastText, '再看已知条件。', reason: '从逗号后面接着念');
      await play(tester, 500);
      expect(caption(tester), '先看题目，再看已', reason: '语音追上来之前画面不动、也不退');
      await h.finish();
    });

    testWidgets('静音：不停下来，按阅读速度接着走，记住选择；打开语音从这句接着念', (tester) async {
      final (h, _, speech) = await listen(tester);
      speech.start();
      await tester.tap(tooltip('静音'));
      await tester.pump();
      expect(speech.speaking, isFalse);
      expect(voiceButton(tester).selected, isFalse);
      expect(h.container.read(preferencesProvider).explainVoice, isFalse);
      await play(tester, 350);
      expect(caption(tester).runes.length, greaterThanOrEqualTo(3), reason: '静音按每秒 10 个字走');

      final before = speech.spoken.length;
      await tester.tap(tooltip('打开语音'));
      await tester.pump();
      expect(speech.spoken.length, before + 1);
      expect(h.container.read(preferencesProvider).explainVoice, isTrue);
      await h.finish();
    });

    testWidgets('安静时段进来是静音；手动打开只管这一次，不记住', (tester) async {
      final (h, _, speech) = await listen(tester, now: lateNight);
      expect(speech.spoken, isEmpty);
      expect(voiceButton(tester).selected, isFalse);
      await tester.tap(tooltip('打开语音'));
      await tester.pump();
      expect(speech.lastText, isNotNull);
      expect(h.container.read(preferencesProvider).explainVoice, isTrue, reason: '记住的选择没被改');
      await h.finish();
    });

    testWidgets('学生上次静音了：进来就是静音', (tester) async {
      final (h, _, speech) = await listen(
        tester,
        overrides: [
          initialPreferencesProvider.overrideWithValue(
            const AppPreferences(explainVoice: false),
          ),
        ],
      );
      expect(speech.spoken, isEmpty);
      expect(voiceButton(tester).tooltip, '打开语音');
      await h.finish();
    });

    testWidgets('家长关了声音：不念，点喇叭只提示', (tester) async {
      final (h, _, speech) = await listen(
        tester,
        overrides: [
          initialParentSettingsProvider.overrideWithValue(
            const ParentSettings(soundAllowed: false),
          ),
        ],
      );
      expect(speech.spoken, isEmpty);
      await tester.tap(tooltip('打开语音'));
      await tester.pump();
      expect(find.text('家长关闭了声音'), findsOneWidget);
      expect(speech.spoken, isEmpty);
      await h.finish();
    });

    testWidgets('读屏开着：进来是静音（读屏会念字幕）', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final (h, _, speech) = await listen(tester);
      expect(speech.spoken, isEmpty);
      await h.finish();
    });

    testWidgets('设备没有中文语音：静音播放，点喇叭时提示一次', (tester) async {
      final (h, _, speech) = await listen(tester, available: false);
      expect(speech.spoken, isEmpty);
      await play(tester, 300);
      expect(caption(tester), '先看已');
      await tester.tap(tooltip('打开语音'));
      await tester.pump();
      expect(find.text('朗读暂时用不了，先看字幕'), findsOneWidget);
      await h.finish();
    });

    testWidgets('念到一半出错：提示一次，转成静音接着播', (tester) async {
      final (h, _, speech) = await listen(tester);
      speech.start();
      await tester.pump();
      speech.fail();
      await tester.pump();
      expect(find.text('朗读暂时用不了，先看字幕'), findsOneWidget);
      expect(voiceButton(tester).selected, isFalse);
      await play(tester, 300);
      expect(caption(tester).runes.length, greaterThanOrEqualTo(2));
      await h.finish();
    });

    testWidgets('跳到下一步：上一句的语音停，念下一句；换语速按新语速重念', (tester) async {
      final (h, _, speech) = await listen(tester);
      speech.start();
      await tester.tap(tooltip('下一步'));
      await tester.pump();
      expect(speech.lastText, '再列个方程。');
      expect(speech.spoken.last.rate, 1);

      await chooseSpeed(tester, '标准语速', '1.5×');
      expect(speech.lastText, '再列个方程。');
      expect(speech.spoken.last.rate, 1.5);
      await h.finish();
    });

    testWidgets('切走 App：语音停；回来接着念', (tester) async {
      final (h, _, speech) = await listen(tester);
      speech.start();
      leaveApp(tester);
      await tester.pump();
      expect(speech.speaking, isFalse);
      final before = speech.spoken.length;
      returnToApp(tester);
      await tester.pump();
      expect(speech.spoken.length, before + 1);
      await h.finish();
    });

    testWidgets('离开页面：语音停', (tester) async {
      final (h, _, speech) = await listen(tester);
      speech.start();
      h.go(AppRoutes.home);
      await h.settle(6);
      expect(speech.speaking, isFalse);
      await h.finish();
    });
  });

  group('题目协同标注（explain.md「题目协同标注」）', () {
    const problem = Problem(
      id: 'marks-discount',
      stem: r'某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\%$。求该商品的标价是多少元？',
    );

    /// 带着题目进来（题目旁的入口就是这样带的），题目一进来就在左边。
    Future<(AppHarness, FakeTutor)> openOn(WidgetTester tester) async {
      final h = AppHarness(tester);
      final fake = FakeTutor();
      await h.start(
        demoData: false,
        overrides: [tutorRepositoryProvider.overrideWithValue(fake)],
      );
      h.container
          .read(appRouterProvider)
          .go(
            AppRoutes.explain('s1'),
            extra: const ProblemExplanationRequest(
              problem: problem,
              direct: false,
            ),
          );
      await tester.pump();
      await tester.pump();
      return (h, fake);
    }

    List<TextRange> marked(WidgetTester tester) => [
      for (final text in tester.widgetList<AppMarkedText>(
        find.byType(AppMarkedText),
      ))
        ...text.marks,
    ];

    BoardAct quote(String text, {int at = 0}) =>
        BoardAct(act: BoardActKind.mark, quote: text, at: at);

    testWidgets('讲到哪个条件，题目上就在那几个字下面亮；讲完一句就淡出', (tester) async {
      final (h, fake) = await openOn(tester);
      await deliver(tester, fake, [
        _started,
        _beat('b1', '进价是八十元，按八折卖。', [
          quote('进价为 80 元', at: 2),
          quote('按标价的八折出售', at: 7),
        ]),
        _beat('b2', '先设标价。', [_card('c1', 'method', '设未知数')]),
        _done,
      ]);
      expect(marked(tester), isEmpty);
      await play(tester, 250);
      final first = marked(tester);
      expect(first, hasLength(1));
      expect(problem.stem.substring(first.single.start, first.single.end), '进价为 80 元');
      await play(tester, 600);
      expect(marked(tester), hasLength(2));
      await play(tester, 800); // 进了第二拍
      expect(progress('2 / 2'), findsOneWidget);
      expect(marked(tester), isEmpty);
      await h.finish();
    });

    testWidgets('播完了不留标注', (tester) async {
      final (h, fake) = await openOn(tester);
      await deliver(tester, fake, [
        _started,
        _beat('b1', '答案就是标价。', [quote('求该商品的标价是多少元')]),
        _done,
      ]);
      await play(tester, 100);
      expect(marked(tester), hasLength(1));
      await play(tester, 1500);
      expect(find.text('看完了'), findsOneWidget);
      expect(marked(tester), isEmpty);
      await h.finish();
    });
  });
}
